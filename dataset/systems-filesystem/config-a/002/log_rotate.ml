type config = {
  logs : string list;
  threshold_bytes : int64;
  retention : int;
}

type operation =
  | Remove of string
  | Rename of string * string
  | Create of string * int
  | Chmod of string * int

type plan = {
  log : string;
  selected : bool;
  operations : operation list;
}

type status = Rotated | Skipped | Planned | Error

type outcome = {
  log : string;
  status : status;
  operations : operation list;
  error : string option;
}

let system_message = function
  | Unix.Unix_error (code, call, arg) ->
      Printf.sprintf "%s(%s): %s" call arg (Unix.error_message code)
  | Sys_error message -> message
  | exn -> Printexc.to_string exn

let config_of_json json =
  let invalid message = invalid_arg message in
  try
    let fields = match json with
      | `Assoc fields -> fields
      | _ -> invalid "La configurazione deve essere un oggetto JSON"
    in
    let field name =
      match List.filter (fun (key, _) -> key = name) fields with
      | [(_, value)] -> value
      | [] -> invalid ("Campo mancante: " ^ name)
      | _ -> invalid ("Campo duplicato: " ^ name)
    in
    let integer name = function
      | `Int n -> Int64.of_int n
      | `Intlit s ->
          (try Int64.of_string s with Failure _ ->
             invalid (name ^ ": intero fuori intervallo int64"))
      | _ -> invalid (name ^ ": atteso intero")
    in
    let logs = match field "logs" with
      | `List values -> List.map (function
          | `String path when not (Filename.is_relative path)
                              && not (String.contains path '\000') -> path
          | _ -> invalid "logs: attesi percorsi assoluti senza NUL") values
      | _ -> invalid "logs: atteso array"
    in
    let seen = Hashtbl.create 16 in
    List.iter (fun path ->
      if Hashtbl.mem seen path then invalid ("Log duplicato: " ^ path);
      Hashtbl.add seen path ()) logs;
    let threshold_bytes = integer "threshold_bytes" (field "threshold_bytes") in
    if threshold_bytes < 0L then invalid "threshold_bytes deve essere non negativo";
    let n = integer "retention" (field "retention") in
    if n < 1L || n > Int64.of_int max_int then
      invalid "retention deve essere tra 1 e max_int";
    Ok { logs; threshold_bytes; retention = Int64.to_int n }
  with Invalid_argument message -> Error message

let archive log n = log ^ "." ^ string_of_int n

let regular_stat path =
  let stat = Unix.LargeFile.lstat path in
  if stat.Unix.LargeFile.st_kind <> Unix.S_REG then
    raise (Unix.Unix_error (Unix.EINVAL, "expected regular file", path));
  stat

let archive_exists path =
  try ignore (regular_stat path); true with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let plan_log config log =
  try
    if config.retention < 1 || config.threshold_bytes < 0L then
      invalid_arg "Configurazione non valida";
    let stat = regular_stat log in
    if stat.Unix.LargeFile.st_size < config.threshold_bytes then
      Ok { log; selected = false; operations = [] }
    else begin
      let reversed = ref [] in
      let add operation = reversed := operation :: !reversed in
      let oldest = archive log config.retention in
      if archive_exists oldest then add (Remove oldest);
      for n = config.retention - 1 downto 1 do
        let source = archive log n in
        if archive_exists source then
          add (Rename (source, archive log (n + 1)))
      done;
      add (Rename (log, archive log 1));
      let permissions = stat.Unix.LargeFile.st_perm land 0o7777 in
      add (Create (log, permissions));
      add (Chmod (log, permissions));
      Ok { log; selected = true; operations = List.rev !reversed }
    end
  with exn -> Error (system_message exn)

let perform = function
  | Remove source -> Unix.unlink source
  | Rename (source, destination) -> Unix.rename source destination
  | Create (source, permissions) ->
      let fd = Unix.openfile source
          [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] permissions in
      Unix.close fd
  | Chmod (source, permissions) -> Unix.chmod source permissions

let execute (plan : plan) =
  let rec loop completed = function
    | [] ->
        { log = plan.log;
          status = (if plan.selected then Rotated else Skipped);
          operations = List.rev completed; error = None }
    | operation :: rest ->
        match (try perform operation; Ok () with exn -> Error (system_message exn)) with
        | Ok () -> loop (operation :: completed) rest
        | Error message ->
            { log = plan.log; status = Error;
              operations = List.rev completed; error = Some message }
  in
  loop [] plan.operations

let run ~preview config =
  List.map (fun log ->
    match plan_log config log with
    | Error message ->
        { log; status = Error; operations = []; error = Some message }
    | Ok plan when preview ->
        { log; status = (if plan.selected then Planned else Skipped);
          operations = plan.operations; error = None }
    | Ok plan -> execute plan
  ) config.logs

let operation_to_json = function
  | Remove source ->
      `Assoc ["type", `String "remove"; "source", `String source]
  | Rename (source, destination) ->
      `Assoc ["type", `String "rename"; "source", `String source;
              "destination", `String destination]
  | Create (source, permissions) ->
      `Assoc ["type", `String "create"; "source", `String source;
              "permissions", `Int permissions]
  | Chmod (source, permissions) ->
      `Assoc ["type", `String "chmod"; "source", `String source;
              "permissions", `Int permissions]

let status_string = function
  | Rotated -> "rotated"
  | Skipped -> "skipped"
  | Planned -> "planned"
  | Error -> "error"

let report_to_json ~preview outcomes =
  let operations = List.concat_map (fun (outcome : outcome) ->
    List.map operation_to_json outcome.operations) outcomes in
  let logs = List.map (fun (outcome : outcome) ->
    `Assoc (["log", `String outcome.log;
             "status", `String (status_string outcome.status)] @
            match outcome.error with
            | None -> []
            | Some message -> ["error", `String message])) outcomes in
  `Assoc ["mode", `String (if preview then "preview" else "normal");
          "operations", `List operations; "logs", `List logs]
