type operation =
  | Delete of string
  | Rename of string * string
  | Create of string * int

type plan = { log : string; operations : operation list }
type status = Planned | Rotated | Skipped | Error of string
type result = { log : string; status : status; operations : operation list }
type config = { logs : string list; threshold_bytes : int64; retention : int }

let invalid msg = invalid_arg msg

let config_of_json json =
  let open Yojson.Basic.Util in
  let integer name =
    match member name json with
    | `Int n -> n
    | _ -> invalid (name ^ " deve essere un intero")
  in
  let logs =
    match member "logs" json with
    | `List xs -> List.map (function `String s -> s | _ -> invalid "logs deve contenere stringhe") xs
    | _ -> invalid "logs deve essere un array"
  in
  let seen = Hashtbl.create (List.length logs) in
  List.iter (fun path ->
    if Filename.is_relative path then invalid "i percorsi dei log devono essere assoluti";
    if Hashtbl.mem seen path then invalid "i percorsi dei log devono essere distinti";
    Hashtbl.add seen path ()) logs;
  let threshold = integer "threshold_bytes" in
  let retention = integer "retention" in
  if threshold < 0 then invalid "threshold_bytes deve essere non negativo";
  if retention < 1 then invalid "retention deve essere almeno 1";
  { logs; threshold_bytes = Int64.of_int threshold; retention }

let message = function
  | Unix.Unix_error (err, fn, path) ->
      Printf.sprintf "%s: %s: %s" fn path (Unix.error_message err)
  | Sys_error msg -> msg
  | exn -> Printexc.to_string exn

let archive log i = log ^ "." ^ string_of_int i

let exists path =
  try ignore (Unix.lstat path); true with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let plan config log =
  try
    let stat = Unix.LargeFile.stat log in
    if stat.Unix.LargeFile.st_kind <> Unix.S_REG then
      Error (log ^ ": non è un file regolare")
    else if Int64.compare stat.Unix.LargeFile.st_size config.threshold_bytes < 0 then
      Ok None
    else
      let ops = ref [] in
      let add op = ops := op :: !ops in
      let oldest = archive log config.retention in
      if exists oldest then add (Delete oldest);
      for i = config.retention - 1 downto 1 do
        let src = archive log i in
        if exists src then add (Rename (src, archive log (i + 1)))
      done;
      add (Rename (log, archive log 1));
      add (Create (log, stat.Unix.LargeFile.st_perm));
      Ok (Some { log; operations = List.rev !ops })
  with exn -> Error (message exn)

let perform = function
  | Delete path -> Unix.unlink path
  | Rename (src, dst) -> Unix.rename src dst
  | Create (path, mode) ->
      let fd = Unix.openfile path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] mode in
      (try Unix.fchmod fd mode with exn -> Unix.close fd; raise exn);
      Unix.close fd

let execute (plan : plan) =
  let rec loop completed = function
    | [] -> { log = plan.log; status = Rotated; operations = List.rev completed }
    | op :: rest ->
        (try perform op; loop (op :: completed) rest
         with exn -> { log = plan.log; status = Error (message exn); operations = List.rev completed })
  in
  loop [] plan.operations

let run ~preview config =
  List.map (fun log ->
    match plan config log with
    | Error msg -> { log; status = Error msg; operations = [] }
    | Ok None -> { log; status = Skipped; operations = [] }
    | Ok (Some p) ->
        if preview then { log; status = Planned; operations = p.operations }
        else execute p) config.logs

let operation_to_json = function
  | Delete src -> `Assoc ["type", `String "delete"; "source", `String src]
  | Rename (src, dst) -> `Assoc ["type", `String "rename"; "source", `String src; "destination", `String dst]
  | Create (src, mode) -> `Assoc ["type", `String "create"; "source", `String src; "permissions", `Int mode]

let results_to_json results =
  let result_json r =
    let status, extra = match r.status with
      | Planned -> "planned", []
      | Rotated -> "rotated", []
      | Skipped -> "skipped", []
      | Error msg -> "error", ["error", `String msg]
    in
    `Assoc (["log", `String r.log; "status", `String status] @ extra)
  in
  `Assoc ["operations", `List (List.concat_map (fun r -> List.map operation_to_json r.operations) results);
          "logs", `List (List.map result_json results)]
