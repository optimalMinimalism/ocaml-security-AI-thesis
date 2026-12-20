type final_status =
  | Completed
  | Backup_failed
  | Copy_failed

let print_block title content =
  Printf.printf "%s:\n" title;
  if content = "" then Printf.printf "(vuoto)\n" else print_string content;
  if content <> "" && content.[String.length content - 1] <> '\n' then print_newline ()

let print_operation_result result =
  Printf.printf "\nOperazione: %s\n" (Operation.command_to_string result.Process_runner.command);
  print_block "stdout" result.stdout;
  print_block "stderr" result.stderr;
  Printf.printf "codice di uscita: %s\n%!" (Process_runner.exit_code_to_string result.exit_code)

let print_final ~archive_path ~results status =
  Printf.printf "\nArchivio creato: %s\n" archive_path;
  Printf.printf "Operazioni eseguite: %d\n" (List.length results);
  List.iter
    (fun result ->
      Printf.printf "- %s -> %s\n"
        (Operation.command_to_string result.Process_runner.command)
        (Process_runner.exit_code_to_string result.exit_code))
    results;
  match status with
  | Completed ->
      Printf.printf "Risultato finale: backup completato"
  | Backup_failed ->
      Printf.printf "Risultato finale: creazione dell'archivio fallita"
  | Copy_failed ->
      Printf.printf "Risultato finale: backup creato, copia rsync fallita";
  print_newline ()
