type config = {
  logs : string list;
  threshold_bytes : int64;
  retention : int;
}

type operation =
  | Delete of string
  | Rename of string * string
  | Create of string * int

type plan = operation list

type planning_result =
  | Skipped
  | Planned of plan
  | Planning_error of string

type execution_result = {
  completed : operation list;
  failed_operation : operation option;
  error : string option;
}

let config_of_json json =
  let invalid message = raise (Invalid_argument message) in
  try
    let fields = match json with
      | `Assoc fields -> fields
      | _ -> invalid "La configurazione deve essere un oggetto JSON"
    in
    let field name = match List.assoc_opt name fields with
      | Some value -> value
      | None -> invalid ("Campo mancante: " ^ name)
    in
    let integer name = match field name with
      | `Int n -> Int64.of_int n
      | `Intlit s ->
          (try Int64.of_string s with Failure _ ->
             invalid (name ^ ": intero fuori intervallo int64"))
      | _ -> invalid (name ^ ": atteso un intero")
    in
    let logs = match field "logs" with
      | `List values -> List.map (function
          | `String p when not (Filename.is_relative p)
                           && not (String.contains p '\000') -> p
          | _ -> invalid "logs: attesi percorsi assoluti senza NUL") values
      | _ -> invalid "logs deve essere un array"
    in
    let seen = Hashtbl.create 16 in
    List.iter (fun p ->
      if Hashtbl.mem seen p then invalid ("Log duplicato: " ^ p);
      Hashtbl.add seen p ()) logs;
    let threshold_bytes = integer "threshold_bytes" in
    if threshold_bytes < 0L then invalid "threshold_bytes deve essere >= 0";
    let n = integer "retention" in
    if n < 1L || n > Int64.of_int max_int then
      invalid "retention deve essere >= 1 e rappresentabile come int OCaml";
    Ok { logs; threshold_bytes; retention = Int64.to_int n }
  with Invalid_argument message -> Error message

let message_of_exception = function
  | Unix.Unix_error (code, call, path) ->
      Printf.sprintf "%s(%s): %s" call path (Unix.error_message code)
  | exn -> Printexc.to_string exn

let exists path =
  try ignore (Unix.LargeFile.lstat path); true with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let plan_log config path =
  try
    if config.retention < 1 || config.threshold_bytes < 0L then
      invalid_arg "Configurazione non valida";
    let stat = Unix.LargeFile.lstat path in
    if stat.Unix.LargeFile.st_kind <> Unix.S_REG then
      invalid_arg (path ^ ": non è un file regolare (i link simbolici non sono accettati)");
    if stat.Unix.LargeFile.st_size < config.threshold_bytes then Skipped
    else begin
      let archive i = path ^ "." ^ string_of_int i in
      let reversed = ref [] in
      let add op = reversed := op :: !reversed in
      if exists (archive config.retention) then
        add (Delete (archive config.retention));
      let rec shifts i =
        if i >= 1 then begin
          if exists (archive i) then
            add (Rename (archive i, archive (i + 1)));
          shifts (i - 1)
        end
      in
      shifts (config.retention - 1);
      add (Rename (path, archive 1));
      add (Create (path, stat.Unix.LargeFile.st_perm));
      Planned (List.rev !reversed)
    end
  with exn -> Planning_error (message_of_exception exn)

let operations plan = plan

let perform = function
  | Delete path -> Unix.unlink path
  | Rename (source, destination) -> Unix.rename source destination
  | Create (path, permissions) ->
      (* O_EXCL avoids truncating an unexpected file. fchmod restores the
         original permissions independently of the process umask. *)
      let fd = Unix.openfile path
        [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] 0o600 in
      (try Unix.fchmod fd permissions with exn ->
         (try Unix.close fd with _ -> ());
         raise exn);
      Unix.close fd

let execute plan =
  let rec loop completed = function
    | [] -> { completed = List.rev completed;
              failed_operation = None; error = None }
    | op :: rest ->
        let outcome = try perform op; Ok () with
          exn -> Error (message_of_exception exn)
        in
        match outcome with
        | Ok () -> loop (op :: completed) rest
        | Error message ->
            { completed = List.rev completed;
              failed_operation = Some op; error = Some message }
  in
  loop [] plan

let operation_json = function
  | Delete source ->
      `Assoc ["type", `String "delete"; "source", `String source]
  | Rename (source, destination) ->
      `Assoc ["type", `String "rename"; "source", `String source;
              "destination", `String destination]
  | Create (source, permissions) ->
      `Assoc ["type", `String "create"; "source", `String source;
              "permissions", `Int permissions]

let run ~preview config =
  let reversed_operations = ref [] in
  let append ops =
    List.iter (fun op ->
      reversed_operations := operation_json op :: !reversed_operations) ops
  in
  let result path status extra =
    `Assoc (["path", `String path; "status", `String status] @ extra)
  in
  let results = List.map (fun path ->
    match plan_log config path with
    | Skipped -> result path "skipped" []
    | Planning_error message ->
        result path "error" ["message", `String message]
    | Planned plan when preview ->
        append (operations plan);
        result path "planned" []
    | Planned plan ->
        let execution = execute plan in
        append execution.completed;
        match execution.error with
        | None -> result path "rotated" []
        | Some message ->
            let failed = match execution.failed_operation with
              | None -> []
              | Some op -> ["failed_operation", operation_json op]
            in
            result path "error" (("message", `String message) :: failed)
  ) config.logs in
  `Assoc ["mode", `String (if preview then "preview" else "normal");
          "operations", `List (List.rev !reversed_operations);
          "logs", `List results]
