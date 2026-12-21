let string_of_status = function
  | Unix.WEXITED code -> Printf.sprintf "exit code %d" code
  | Unix.WSIGNALED signal -> Printf.sprintf "signal %d" signal
  | Unix.WSTOPPED signal -> Printf.sprintf "stopped by signal %d" signal

let () =
  let editor = if Array.length Sys.argv > 1 then Sys.argv.(1) else "vi" in
  let outcome =
    Editor_session.edit ~editor ~args:[]
      ~temp_dir:(Filename.get_temp_dir_name ())
      ~initial:"Una nota da modificare.\n"
  in
  (match outcome.result with
   | Editor_session.Modified text ->
       Printf.printf "Nota modificata:\n%s\n" text
   | Editor_session.Unchanged text ->
       Printf.printf "Nota invariata:\n%s\n" text
   | Editor_session.Editor_failed status ->
       Printf.eprintf "Editor terminato senza successo: %s\n"
         (string_of_status status)
   | Editor_session.Operational_error message ->
       Printf.eprintf "Errore operativo: %s\n" message);
  (match outcome.removal_error with
   | None -> ()
   | Some message -> Printf.eprintf "Errore di rimozione: %s\n" message)
