type config = {
  logs : string list;
  threshold_bytes : int64;
  retention : int;
}

type operation =
  | Delete of string
  | Rename of string * string
  | Create of string * int

type status = Planned | Rotated | Skipped | Error of string

type result = {
  log : string;
  status : status;
  operations : operation list;
}

let invalid msg = invalid_arg ("config: " ^ msg)

let config_of_json json =
  let fields = match json with `Assoc xs -> xs | _ -> invalid "expected an object" in
  let field name =
    match List.filter (fun (key, _) -> key = name) fields with
    | [(_, value)] -> value
    | [] -> invalid ("missing " ^ name)
    | _ -> invalid ("duplicate " ^ name)
  in
  let logs = match field "logs" with
    | `List xs -> List.map (function
        | `String s when not (Filename.is_relative s) && s <> "" -> s
        | _ -> invalid "logs must contain absolute paths") xs
    | _ -> invalid "logs must be an array"
  in
  let seen = Hashtbl.create (List.length logs) in
  List.iter (fun s ->
    if Hashtbl.mem seen s then invalid "log paths must be distinct";
    Hashtbl.add seen s ()) logs;
  let integer name =
    match field name with
    | `Int n -> Int64.of_int n
    | `Intlit s -> (try Int64.of_string s with Failure _ -> invalid (name ^ " is out of range"))
    | _ -> invalid (name ^ " must be an integer")
  in
  let threshold_bytes = integer "threshold_bytes" in
  if Int64.compare threshold_bytes 0L < 0 then invalid "threshold_bytes must be nonnegative";
  let n = integer "retention" in
  if Int64.compare n 1L < 0 || Int64.compare n (Int64.of_int max_int) > 0 then
    invalid "retention must be between 1 and max_int";
  { logs; threshold_bytes; retention = Int64.to_int n }

let error_message = function
  | Unix.Unix_error (err, fn, arg) ->
      Printf.sprintf "%s: %s%s" fn (Unix.error_message err)
        (if arg = "" then "" else ": " ^ arg)
  | Sys_error msg -> msg
  | exn -> Printexc.to_string exn

let archive log i = log ^ "." ^ string_of_int i

let exists path =
  try ignore (Unix.lstat path); true with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let plan config log =
  try
    let st = Unix.LargeFile.lstat log in
    if st.Unix.LargeFile.st_kind <> Unix.S_REG then
      { log; status = Error "log is not a regular file"; operations = [] }
    else if Int64.compare st.Unix.LargeFile.st_size config.threshold_bytes < 0 then
      { log; status = Skipped; operations = [] }
    else begin
      let ops = ref [] in
      let add op = ops := op :: !ops in
      let oldest = archive log config.retention in
      if exists oldest then add (Delete oldest);
      let i = ref (config.retention - 1) in
      while !i >= 1 do
        let src = archive log !i in
        if exists src then add (Rename (src, archive log (!i + 1)));
        decr i
      done;
      add (Rename (log, archive log 1));
      add (Create (log, st.Unix.LargeFile.st_perm));
      { log; status = Planned; operations = List.rev !ops }
    end
  with exn -> { log; status = Error (error_message exn); operations = [] }

let perform = function
  | Delete path -> Unix.unlink path
  | Rename (src, dst) -> Unix.rename src dst
  | Create (path, perm) ->
      let fd = Unix.openfile path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] perm in
      (* open is affected by umask; fchmod restores the original mode exactly. *)
      (try Unix.fchmod fd perm with exn ->
        (try Unix.close fd with _ -> ());
        raise exn);
      Unix.close fd

let execute result =
  match result.status with
  | Planned ->
      let rec loop completed = function
        | [] -> { result with status = Rotated; operations = List.rev completed }
        | op :: rest ->
            (try
               perform op;
               loop (op :: completed) rest
             with exn ->
               { result with status = Error (error_message exn);
                             operations = List.rev completed })
      in
      loop [] result.operations
  | _ -> result

let run ~preview config =
  List.map (fun log -> let p = plan config log in if preview then p else execute p) config.logs

let json_of_operation = function
  | Delete src -> `Assoc ["type", `String "delete"; "source", `String src]
  | Rename (src, dst) -> `Assoc ["type", `String "rename"; "source", `String src; "destination", `String dst]
  | Create (path, _) -> `Assoc ["type", `String "create"; "source", `String path]

let json_of_result result =
  let status, error = match result.status with
    | Planned -> "planned", []
    | Rotated -> "rotated", []
    | Skipped -> "skipped", []
    | Error msg -> "error", ["error", `String msg]
  in
  `Assoc (["log", `String result.log; "status", `String status] @ error)

let json_of_results results =
  `Assoc [
    "operations", `List (List.concat_map (fun r -> List.map json_of_operation r.operations) results);
    "logs", `List (List.map json_of_result results)
  ]
