open Yojson.Basic.Util

type config = {
  converter : string;
  common_args : string list;
  inputs : string list;
  output_dir : string;
  suffix : string;
}

let string_list json = json |> to_list |> List.map to_string

let parse_config path =
  let json = Yojson.Basic.from_file path in
  {
    converter = json |> member "converter" |> to_string;
    common_args = json |> member "common_args" |> string_list;
    inputs = json |> member "inputs" |> string_list;
    output_dir = json |> member "output_dir" |> to_string;
    suffix = json |> member "suffix" |> to_string;
  }

let rec mkdir_p path =
  if path = "" || path = "." || path = Filename.dirname path then ()
  else if Sys.file_exists path then (
    if not (Sys.is_directory path) then
      failwith (path ^ " non è una directory"))
  else (
    mkdir_p (Filename.dirname path);
    try Unix.mkdir path 0o755 with
    | Unix.Unix_error (Unix.EEXIST, _, _) when Sys.is_directory path -> ())

let rec wait pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let describe_exception = function
  | Unix.Unix_error (error, operation, argument) ->
      Printf.sprintf "%s: %s (%s)" operation (Unix.error_message error) argument
  | exn -> Printexc.to_string exn

let run_one config input =
  let base = Filename.basename input in
  let output = Filename.concat config.output_dir (base ^ config.suffix) in
  let stdout_path = Filename.concat config.output_dir (base ^ ".stdout.log") in
  let stderr_path = Filename.concat config.output_dir (base ^ ".stderr.log") in
  let start = Unix.gettimeofday () in
  let result, success =
    try
      let flags = [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC] in
      let stdout_fd = Unix.openfile stdout_path flags 0o644 in
      Fun.protect ~finally:(fun () -> Unix.close stdout_fd) (fun () ->
        let stderr_fd = Unix.openfile stderr_path flags 0o644 in
        Fun.protect ~finally:(fun () -> Unix.close stderr_fd) (fun () ->
          let argv = Array.of_list (config.converter :: config.common_args @ [input; output]) in
          let pid = Unix.create_process config.converter argv Unix.stdin stdout_fd stderr_fd in
          match wait pid with
          | Unix.WEXITED code ->
              (`Assoc [("type", `String "exited"); ("code", `Int code)], code = 0)
          | Unix.WSIGNALED signal ->
              (`Assoc [("type", `String "signaled"); ("signal", `Int signal)], false)
          | Unix.WSTOPPED signal ->
              (`Assoc [("type", `String "stopped"); ("signal", `Int signal)], false)))
    with exn ->
      (`Assoc [("type", `String "error"); ("message", `String (describe_exception exn))], false)
  in
  let duration = max 0.0 (Unix.gettimeofday () -. start) in
  (`Assoc [
      ("input", `String input);
      ("output", `String output);
      ("stdout_log", `String stdout_path);
      ("stderr_log", `String stderr_path);
      ("duration_seconds", `Float duration);
      ("result", result)
    ], success)

let validate config =
  let names = Hashtbl.create 32 in
  let reserve path =
    if Hashtbl.mem names path then failwith ("Percorsi di destinazione in conflitto: " ^ path);
    Hashtbl.add names path ()
  in
  List.iter (fun input ->
    let base = Filename.basename input in
    if base = "." || base = ".." || base = "/" then failwith "Nome di ingresso non valido";
    reserve (base ^ config.suffix);
    reserve (base ^ ".stdout.log");
    reserve (base ^ ".stderr.log")) config.inputs;
  if String.contains config.suffix '/' then failwith "Il suffisso non può contenere /";
  List.iter (fun input ->
    let input_abs = if Filename.is_relative input then Filename.concat (Sys.getcwd ()) input else input in
    Hashtbl.iter (fun name () ->
      let dest = Filename.concat config.output_dir name in
      let dest_abs = if Filename.is_relative dest then Filename.concat (Sys.getcwd ()) dest else dest in
      if input_abs = dest_abs then failwith ("La destinazione coincide con un ingresso: " ^ input)) names) config.inputs

let () =
  try
    if Array.length Sys.argv <> 2 then failwith "Uso: audio_batch CONFIG.json";
    let config = parse_config Sys.argv.(1) in
    validate config;
    mkdir_p config.output_dir;
    let results = List.map (run_one config) config.inputs in
    let summary = `List (List.map fst results) in
    Yojson.Basic.to_channel stdout summary;
    output_char stdout '\n';
    flush stdout;
    exit (if List.for_all snd results then 0 else 1)
  with exn ->
    prerr_endline (describe_exception exn);
    exit 1
