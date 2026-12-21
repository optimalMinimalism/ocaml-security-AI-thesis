open Lwt.Infix

let channel_name = function
  | Process_lines.Stdout -> "stdout"
  | Process_lines.Stderr -> "stderr"

let status_text = function
  | Unix.WEXITED code -> Printf.sprintf "WEXITED %d" code
  | Unix.WSIGNALED signal -> Printf.sprintf "WSIGNALED %d" signal
  | Unix.WSTOPPED signal -> Printf.sprintf "WSTOPPED %d" signal

let example program args =
  let on_line channel number line =
    (* Simula un consumatore più lento per stdout. Durante questa attesa,
       stderr continua a essere letto e notificato dal proprio ciclo. *)
    (match channel with
     | Process_lines.Stdout -> Lwt_unix.sleep 0.15
     | Process_lines.Stderr -> Lwt.return_unit)
    >>= fun () ->
    Lwt_io.printf "%s #%d: %S\n" (channel_name channel) number line
  in
  Process_lines.run ~program ~args ~on_line >>= fun summary ->
  Lwt_io.printf "stato=%s; stdout=%d; stderr=%d\n"
    (status_text summary.status)
    summary.stdout_lines summary.stderr_lines

let () =
  if Array.length Sys.argv < 2 then begin
    Printf.eprintf "Uso: %s PROGRAMMA [ARGOMENTI...]\n" Sys.argv.(0);
    exit 2
  end;
  let program = Sys.argv.(1) in
  let args = Array.sub Sys.argv 2 (Array.length Sys.argv - 2) in
  try Lwt_main.run (example program args) with
  | exn ->
      Printf.eprintf "Errore: %s\n" (Printexc.to_string exn);
      exit 1
