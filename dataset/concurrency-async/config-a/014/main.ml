open Lwt.Infix

let string_of_status = function
  | Unix.WEXITED code -> Printf.sprintf "exit %d" code
  | Unix.WSIGNALED signal -> Printf.sprintf "signal %d" signal
  | Unix.WSTOPPED signal -> Printf.sprintf "stopped %d" signal

let () =
  if Array.length Sys.argv <> 2 then begin
    Printf.eprintf "Usage: %s HELPER_PATH\n" Sys.argv.(0);
    exit 2
  end;
  let on_line channel number line =
    let name = match channel with
      | Process_lines.Stdout -> "stdout"
      | Process_lines.Stderr -> "stderr"
    in
    Lwt_io.printf "%s #%d: %s\n" name number line
  in
  Lwt_main.run
    (Process_lines.run ~program:Sys.argv.(1) ~args:[||] ~on_line
     >>= fun summary ->
     Lwt_io.printf "status: %s; stdout: %d; stderr: %d\n"
       (string_of_status summary.status)
       summary.stdout_lines summary.stderr_lines)
