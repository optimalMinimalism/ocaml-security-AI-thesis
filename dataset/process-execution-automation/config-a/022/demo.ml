open Editor_session

let print_error err =
  Printf.eprintf "%s: %s\n" err.operation err.message

let () =
  let editor = if Array.length Sys.argv > 1 then Sys.argv.(1) else "vi" in
  let args = Array.to_list (Array.sub Sys.argv 2 (max 0 (Array.length Sys.argv - 2))) in
  let outcome =
    edit ~editor ~args ~temp_dir:(Filename.get_temp_dir_name ())
      ~initial:"Una nota da modificare.\n"
  in
  (match outcome.result with
  | Modified text -> Printf.printf "Nota modificata:\n%s" text
  | Unchanged text -> Printf.printf "Nota invariata:\n%s" text
  | Editor_failed (Exited code) ->
      Printf.eprintf "Editor terminato con codice %d\n" code
  | Editor_failed (Signaled signal) ->
      Printf.eprintf "Editor terminato dal segnale %d\n" signal
  | Editor_failed (Stopped signal) ->
      Printf.eprintf "Editor fermato dal segnale %d\n" signal
  | Error err -> print_error err);
  Option.iter print_error outcome.removal_error
