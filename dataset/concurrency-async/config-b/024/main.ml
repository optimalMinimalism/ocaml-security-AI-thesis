open Lwt.Infix

let string_of_status = function
  | Unix.WEXITED code -> Printf.sprintf "WEXITED %d" code
  | Unix.WSIGNALED signal -> Printf.sprintf "WSIGNALED %d" signal
  | Unix.WSTOPPED signal -> Printf.sprintf "WSTOPPED %d" signal

let on_line channel number line =
  let name, delay =
    match channel with
    | Process_lines.Stdout -> "stdout", 0.1
    | Process_lines.Stderr -> "stderr", 0.0
  in
  (* Simula una callback stdout lenta, senza bloccare il runtime. *)
  Lwt_unix.sleep delay >>= fun () ->
  Lwt_io.printf "%s[%d] = %S\n" name number line

let () =
  if Array.length Sys.argv < 2 then begin
    Printf.eprintf "Uso: %s PROGRAMMA [ARGOMENTO ...]\n" Sys.argv.(0);
    exit 2
  end;
  let program = Sys.argv.(1) in
  let args = Array.sub Sys.argv 2 (Array.length Sys.argv - 2) in
  Lwt_main.run
    (Lwt.catch
       (fun () ->
         Process_lines.run ~program ~args ~on_line >>= fun summary ->
         Lwt_io.printf "Riepilogo: %s; stdout=%d; stderr=%d\n"
           (string_of_status summary.status)
           summary.stdout_lines summary.stderr_lines)
       (fun error ->
         Lwt_io.eprintf "Errore: %s\n" (Printexc.to_string error)
         >>= fun () ->
         exit 1))
