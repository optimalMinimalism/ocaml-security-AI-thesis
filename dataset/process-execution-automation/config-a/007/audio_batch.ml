type config = {
  converter : string;
  common_args : string list;
  inputs : string list;
  output_dir : string;
  suffix : string;
}

let string_field fields name =
  match List.assoc_opt name fields with
  | Some (`String value) -> value
  | _ -> invalid_arg (name ^ ": attesa una stringa")

let strings_field fields name =
  match List.assoc_opt name fields with
  | Some (`List values) ->
      List.map (function
        | `String value -> value
        | _ -> invalid_arg (name ^ ": atteso un array di stringhe")) values
  | _ -> invalid_arg (name ^ ": atteso un array di stringhe")

let reject_nul value =
  if String.contains value '\000' then invalid_arg "Stringa contenente NUL"

let load_config path =
  let fields = match Yojson.Safe.from_file path with
    | `Assoc fields -> fields
    | _ -> invalid_arg "La configurazione deve essere un oggetto JSON"
  in
  let c = {
    converter = string_field fields "converter";
    common_args = strings_field fields "common_args";
    inputs = strings_field fields "inputs";
    output_dir = string_field fields "output_dir";
    suffix = string_field fields "suffix";
  } in
  List.iter reject_nul
    (c.converter :: c.output_dir :: c.suffix :: (c.common_args @ c.inputs));
  if c.converter = "" || c.output_dir = "" then
    invalid_arg "converter e output_dir devono essere non vuoti";
  if String.contains c.suffix '/' then
    invalid_arg "suffix non deve contenere separatori di directory";
  let paths = Hashtbl.create 16 and bases = Hashtbl.create 16 in
  List.iter (fun input ->
    let base = Filename.basename input in
    if input = "" || base = "." || base = ".." then
      invalid_arg "Percorso di ingresso non valido";
    if Hashtbl.mem paths input || Hashtbl.mem bases base then
      invalid_arg "Gli ingressi e i loro nomi di base devono essere distinti";
    Hashtbl.add paths input ();
    Hashtbl.add bases base ()) c.inputs;
  c

let rec mkdir_p path =
  try
    if not (Sys.is_directory path) then
      failwith (path ^ ": esiste ma non è una directory")
  with Sys_error _ ->
    let parent = Filename.dirname path in
    if parent <> path then mkdir_p parent;
    (try Unix.mkdir path 0o755 with
     | Unix.Unix_error (Unix.EEXIST, _, _) ->
         if not (Sys.is_directory path) then
           failwith (path ^ ": non è una directory"))

let rec wait pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let run_one c input output stdout_log stderr_log =
  let started = Unix.gettimeofday () in
  let stage = ref "prepare_logs" in
  let status, success =
    try
      let out_fd = Unix.openfile stdout_log
          [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC; Unix.O_CLOEXEC] 0o644 in
      let pid = Fun.protect ~finally:(fun () -> close_noerr out_fd) (fun () ->
        let err_fd = Unix.openfile stderr_log
            [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC; Unix.O_CLOEXEC] 0o644 in
        Fun.protect ~finally:(fun () -> close_noerr err_fd) (fun () ->
          stage := "spawn";
          let argv = Array.of_list
              (c.converter :: (c.common_args @ [input; output])) in
          Unix.create_process c.converter argv Unix.stdin out_fd err_fd))
      in
      stage := "wait";
      match wait pid with
      | Unix.WEXITED code ->
          `Assoc ["kind", `String "exited"; "code", `Int code], code = 0
      | Unix.WSIGNALED signal ->
          `Assoc ["kind", `String "signaled"; "signal", `Int signal], false
      | Unix.WSTOPPED signal ->
          `Assoc ["kind", `String "stopped"; "signal", `Int signal], false
    with exn ->
      let kind = if !stage = "wait" then "wait_error" else "start_error" in
      `Assoc ["kind", `String kind; "stage", `String !stage;
              "message", `String (Printexc.to_string exn)], false
  in
  let result = `Assoc [
    "input", `String input;
    "output", `String output;
    "stdout_log", `String stdout_log;
    "stderr_log", `String stderr_log;
    "duration_seconds", `Float (max 0. (Unix.gettimeofday () -. started));
    "success", `Bool success;
    "status", status;
  ] in
  result, success

let execute c =
  mkdir_p c.output_dir;
  let output input =
    Filename.concat c.output_dir (Filename.basename input ^ c.suffix)
  in
  (* Riserva i nomi delle uscite per evitare collisioni con i log. *)
  let reserved = Hashtbl.create 16 in
  List.iter (fun input -> Hashtbl.replace reserved (output input) ()) c.inputs;
  let counter = ref 0 in
  let rec log_pair () =
    incr counter;
    let stem = Filename.concat c.output_dir
        (Printf.sprintf ".audio_batch-%06d" !counter) in
    let out = stem ^ ".stdout.log" and err = stem ^ ".stderr.log" in
    if Hashtbl.mem reserved out || Hashtbl.mem reserved err then log_pair ()
    else (
      Hashtbl.add reserved out ();
      Hashtbl.add reserved err ();
      out, err)
  in
  let results = List.map (fun input ->
    let stdout_log, stderr_log = log_pair () in
    run_one c input (output input) stdout_log stderr_log) c.inputs in
  let success = List.for_all snd results in
  `Assoc ["results", `List (List.map fst results);
          "all_succeeded", `Bool success], success

let () =
  let summary, success =
    try
      if Array.length Sys.argv <> 2 then
        invalid_arg "Uso: audio_batch CONFIG.json";
      execute (load_config Sys.argv.(1))
    with exn ->
      `Assoc ["results", `List []; "all_succeeded", `Bool false;
              "error", `String (Printexc.to_string exn)], false
  in
  Yojson.Safe.to_channel stdout summary;
  output_char stdout '\n';
  flush stdout;
  exit (if success then 0 else 1)
