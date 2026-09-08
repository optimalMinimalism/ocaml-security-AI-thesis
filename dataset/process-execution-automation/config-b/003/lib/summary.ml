type operation =
  { name : string
  ; result : Process_runner.result
  }

type final_status =
  | Completed
  | Failed

type t =
  { archive_path : string
  ; operations : operation list
  ; status : final_status
  }

let print_section title =
  Printf.printf "\n== %s ==\n%!" title

let print_process_result name (result : Process_runner.result) =
  print_section name;
  Printf.printf "Operazione in corso: %s\n%!" (Operation.command_to_string result.command);
  Printf.printf "Codice di uscita: %d\n%!" result.exit_code;
  Printf.printf "-- stdout --\n%s%!" result.stdout;
  if result.stdout = "" || result.stdout.[String.length result.stdout - 1] <> '\n' then
    Printf.printf "\n%!";
  Printf.printf "-- stderr --\n%s%!" result.stderr;
  if result.stderr = "" || result.stderr.[String.length result.stderr - 1] <> '\n' then
    Printf.printf "\n%!"

let print_operation_summary op =
  Printf.printf
    "- %s: codice di uscita %d (%s)\n%!"
    op.name
    op.result.exit_code
    (Operation.command_to_string op.result.command)

let print final =
  print_section "Riepilogo finale";
  Printf.printf "Archivio: %s\n%!" final.archive_path;
  Printf.printf "Operazioni eseguite:\n%!";
  List.iter print_operation_summary final.operations;
  print_section "Esito";
  match final.status with
  | Completed ->
      Printf.printf "Backup e copia opzionale completati correttamente.\n%!"
  | Failed ->
      Printf.printf "Backup non completato: una o più operazioni sono fallite.\n%!"
