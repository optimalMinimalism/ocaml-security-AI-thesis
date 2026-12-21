open Yojson.Basic.Util

type config = {
  converter : string;
  common_args : string list;
  inputs : string list;
  output_dir : string;
  suffix : string;
}

let string_list json = json |> to_list |> List.map to_string

let read_config path =
  let json = Yojson.Basic.from_file path in
  {
    converter = json |> member "converter" |> to_string;
    common_args = json |> member "common_args" |> string_list;
    inputs = json |> member "inputs" |> string_list;
    output_dir = json |> member "output_dir" |> to_string;
    suffix = json |> member "suffix" |> to_string;
  }

let rec mkdir_p dir =
  if dir = "" then invalid_arg "output_dir non può essere vuota";
  if Sys.file_exists dir then (
    if not (Sys.is_directory dir) then
      failwith (dir ^ " non è una directory")
  ) else (
    let parent = Filename.dirname dir in
    if parent <> dir then mkdir_p parent;
    try Unix.mkdir dir 0o755 with
    | Unix.Unix_error (Unix.EEXIST, _, _) when Sys.is_directory dir -> ()
  )

let message_of_exception = function
  | Unix.Unix_error (err, fn, arg) ->
      Printf.sprintf "%s: %s (%s)" fn (Unix.error_message err) arg
  | exn -> Printexc.to_string exn

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let rec waitpid_no_intr pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> waitpid_no_intr pid

let status_json = function
  | Unix.WEXITED code ->
      (`Assoc [("kind", `String "exited"); ("code", `Int code)], code = 0)
  | Unix.WSIGNALED signal ->
      (`Assoc [("kind", `String "signaled"); ("signal", `Int signal)], false)
  | Unix.WSTOPPED signal ->
      (`Assoc [("kind", `String "stopped"); ("signal", `Int signal)], false)

let process config index input =
  let output = Filename.concat config.output_dir (Filename.basename input ^ config.suffix) in
  let stdout_log = Filename.concat config.output_dir (Printf.sprintf ".audio_batch_%d.stdout.log" index) in
  let stderr_log = Filename.concat config.output_dir (Printf.sprintf ".audio_batch_%d.stderr.log" index) in
  let start = Unix.gettimeofday () in
  let status, success =
    try
      let out_fd = Unix.openfile stdout_log [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC] 0o644 in
      Fun.protect ~finally:(fun () -> close_noerr out_fd) (fun () ->
        let err_fd = Unix.openfile stderr_log [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC] 0o644 in
        Fun.protect ~finally:(fun () -> close_noerr err_fd) (fun () ->
          let argv = Array.of_list (config.converter :: config.common_args @ [input; output]) in
          let pid = Unix.create_process config.converter argv Unix.stdin out_fd err_fd in
          status_json (waitpid_no_intr pid)))
    with exn ->
      (`Assoc [("kind", `String "start_error"); ("message", `String (message_of_exception exn))], false)
  in
  let duration = max 0.0 (Unix.gettimeofday () -. start) in
  (`Assoc [
    ("input", `String input);
    ("output", `String output);
    ("stdout_log", `String stdout_log);
    ("stderr_log", `String stderr_log);
    ("duration_seconds", `Float duration);
    ("status", status)
  ], success)

let validate_paths config =
  if String.contains config.suffix '/' then
    invalid_arg "suffix non può contenere separatori di directory";
  let seen = Hashtbl.create 32 in
  let add label path =
    if Hashtbl.mem seen path then
      invalid_arg ("conflitto tra percorsi " ^ label ^ ": " ^ path);
    Hashtbl.add seen path ()
  in
  List.iteri (fun index input ->
    add "output/log" (Filename.basename input ^ config.suffix);
    add "output/log" (Printf.sprintf ".audio_batch_%d.stdout.log" index);
    add "output/log" (Printf.sprintf ".audio_batch_%d.stderr.log" index)
  ) config.inputs

let main () =
  if Array.length Sys.argv <> 2 then
    invalid_arg "uso: audio_batch CONFIG.json";
  let config = read_config Sys.argv.(1) in
  validate_paths config;
  mkdir_p config.output_dir;
  let results = List.mapi (process config) config.inputs in
  let summary = `List (List.map fst results) in
  Yojson.Basic.to_channel stdout summary;
  output_char stdout '\n';
  flush stdout;
  if List.for_all snd results then 0 else 1

let () =
  let code =
    try main () with exn ->
      prerr_endline (message_of_exception exn);
      1
  in
  exit code
