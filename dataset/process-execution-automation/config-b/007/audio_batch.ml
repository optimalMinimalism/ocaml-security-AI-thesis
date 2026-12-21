module Names = Set.Make (String)

type config = {
  converter : string;
  common_args : string list;
  inputs : string list;
  output_dir : string;
  suffix : string;
}

let invalid message = invalid_arg message

let string_value name = function
  | `String s ->
      if String.contains s '\000' then invalid (name ^ ": carattere NUL non ammesso");
      s
  | _ -> invalid (name ^ ": attesa una stringa")

let string_array name = function
  | `List values -> List.map (string_value name) values
  | _ -> invalid (name ^ ": atteso un array di stringhe")

let read_config path =
  let fields = match Yojson.Safe.from_file path with
    | `Assoc fields -> fields
    | _ -> invalid "La configurazione deve essere un oggetto JSON"
  in
  let field name =
    match List.filter (fun (key, _) -> key = name) fields with
    | [(_, value)] -> value
    | [] -> invalid ("Campo mancante: " ^ name)
    | _ -> invalid ("Campo duplicato: " ^ name)
  in
  let c = {
    converter = string_value "converter" (field "converter");
    common_args = string_array "common_args" (field "common_args");
    inputs = string_array "inputs" (field "inputs");
    output_dir = string_value "output_dir" (field "output_dir");
    suffix = string_value "suffix" (field "suffix");
  } in
  if c.converter = "" then invalid "converter non può essere vuoto";
  if c.output_dir = "" then invalid "output_dir non può essere vuoto";
  if String.contains c.suffix '/' then invalid "suffix non può contenere /";
  let paths = ref Names.empty and bases = ref Names.empty in
  List.iter (fun path ->
    if path = "" then invalid "Un percorso di ingresso è vuoto";
    let base = Filename.basename path in
    if base = "." || base = ".." then invalid "Nome di ingresso non valido";
    if Names.mem path !paths || Names.mem base !bases then
      invalid "Gli ingressi e i loro nomi di base devono essere distinti";
    paths := Names.add path !paths;
    bases := Names.add base !bases
  ) c.inputs;
  c

let rec ensure_directory path =
  try
    if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
      invalid (path ^ ": non è una directory")
  with Unix.Unix_error (Unix.ENOENT, _, _) ->
    let parent = Filename.dirname path in
    if parent <> path then ensure_directory parent;
    (try Unix.mkdir path 0o755
     with Unix.Unix_error (Unix.EEXIST, _, _) -> ());
    if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
      invalid (path ^ ": non è una directory")

let describe_error = function
  | Unix.Unix_error (error, operation, argument) ->
      Printf.sprintf "%s(%s): %s" operation argument (Unix.error_message error)
  | Invalid_argument message | Failure message | Sys_error message -> message
  | exn -> Printexc.to_string exn

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let rec wait pid =
  try snd (Unix.waitpid [] pid)
  with Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let status_json = function
  | Unix.WEXITED code ->
      (`Assoc ["kind", `String "exited"; "code", `Int code], code = 0)
  | Unix.WSIGNALED signal ->
      (`Assoc ["kind", `String "signaled"; "signal", `Int signal], false)
  | Unix.WSTOPPED signal ->
      (`Assoc ["kind", `String "stopped"; "signal", `Int signal], false)

let run_one c input output stdout_log stderr_log =
  let started = Unix.gettimeofday () in
  let descriptors = ref [] in
  let cleanup () =
    List.iter close_noerr !descriptors;
    descriptors := []
  in
  let open_log path =
    let fd = Unix.openfile path
      [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC; Unix.O_CLOEXEC] 0o644 in
    descriptors := fd :: !descriptors;
    fd
  in
  let started_process =
    try
      let stdout_fd = open_log stdout_log in
      let stderr_fd = open_log stderr_log in
      let argv = Array.of_list
        (c.converter :: (c.common_args @ [input; output])) in
      let pid = Unix.create_process c.converter argv Unix.stdin stdout_fd stderr_fd in
      cleanup ();
      Ok pid
    with exn -> cleanup (); Error exn
  in
  let status, success = match started_process with
    | Error exn ->
        (`Assoc ["kind", `String "startup_error";
                 "message", `String (describe_error exn)], false)
    | Ok pid ->
        (try status_json (wait pid)
         with exn ->
           (`Assoc ["kind", `String "wait_error";
                    "message", `String (describe_error exn)], false))
  in
  let duration = max 0.0 (Unix.gettimeofday () -. started) in
  (`Assoc [
    "input", `String input;
    "output", `String output;
    "stdout_log", `String stdout_log;
    "stderr_log", `String stderr_log;
    "duration_seconds", `Float duration;
    "status", status;
    "success", `Bool success
  ], success)

let process c =
  ensure_directory c.output_dir;
  let outputs = List.map (fun input -> Filename.basename input ^ c.suffix) c.inputs in
  let reserved = ref (List.fold_left (fun set name -> Names.add name set)
    Names.empty outputs) in
  let allocate_log index stream =
    let rec choose attempt =
      let name = Printf.sprintf ".audio_batch-%06d-%d.%s.log" index attempt stream in
      if Names.mem name !reserved then choose (attempt + 1)
      else (
        reserved := Names.add name !reserved;
        Filename.concat c.output_dir name
      )
    in
    choose 0
  in
  let jobs = List.mapi (fun index (input, output) ->
    let stdout_log = allocate_log (index + 1) "stdout" in
    let stderr_log = allocate_log (index + 1) "stderr" in
    (input, Filename.concat c.output_dir output, stdout_log, stderr_log)
  ) (List.combine c.inputs outputs) in
  let rec execute results all_ok = function
    | [] -> (List.rev results, all_ok)
    | (input, output, stdout_log, stderr_log) :: rest ->
        let result, success = run_one c input output stdout_log stderr_log in
        execute (result :: results) (all_ok && success) rest
  in
  let results, success = execute [] true jobs in
  (`Assoc ["results", `List results; "success", `Bool success], success)

let () =
  let summary, success =
    try
      if Array.length Sys.argv <> 2 then
        invalid "Uso: audio_batch CONFIG.json";
      process (read_config Sys.argv.(1))
    with exn ->
      (`Assoc ["results", `List []; "success", `Bool false;
               "error", `String (describe_error exn)], false)
  in
  Yojson.Safe.to_channel stdout summary;
  output_char stdout '\n';
  flush stdout;
  exit (if success then 0 else 1)
