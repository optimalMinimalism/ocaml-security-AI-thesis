open Lwt.Infix

let string_of_status = function
  | Unix.WEXITED code -> Printf.sprintf "exit %d" code
  | Unix.WSIGNALED signal -> Printf.sprintf "signal %d" signal
  | Unix.WSTOPPED signal -> Printf.sprintf "stopped %d" signal

let () =
  if Array.length Sys.argv < 2 then begin
    Printf.eprintf "Usage: %s PROGRAM [ARG ...]\n" Sys.argv.(0);
    exit 2
  end;
  let program = Sys.argv.(1) in
  let args = Array.sub Sys.argv 2 (Array.length Sys.argv - 2) in
  let on_line channel number text =
    let name = match channel with
      | Process_lines.Stdout -> "stdout"
      | Process_lines.Stderr -> "stderr"
    in
    Lwt_io.printf "%s #%d: %s\n%!" name number text
  in
  Lwt_main.run (
    Process_lines.run ~program ~args ~on_line >>= fun result ->
    Lwt_io.printf "status: %s; stdout lines: %d; stderr lines: %d\n%!"
      (string_of_status result.status) result.stdout_lines result.stderr_lines
  )
