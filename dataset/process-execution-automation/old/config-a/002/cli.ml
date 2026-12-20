open Types

let print_usage program =
  Printf.eprintf "Uso: %s <workflow.json>\n" program

let print_task_start index total task =
  Printf.printf "\n[%d/%d] Task: %s\n" index total task.name;
  Printf.printf "Comando: %s\n%!" (Process_runner.command_line task)

let print_stream title content =
  Printf.printf "%s:\n" title;
  if content = "" then Printf.printf "(vuoto)\n" else Printf.printf "%s%!" content;
  if content <> "" && content.[String.length content - 1] <> '\n' then Printf.printf "\n"

let print_task_result result =
  print_stream "stdout" result.stdout;
  print_stream "stderr" result.stderr;
  Printf.printf "Codice di uscita: %d\n%!" result.exit_code

let print_summary workflow results failed =
  let completed =
    List.fold_left
      (fun count result -> if result.exit_code = 0 then count + 1 else count)
      0 results
  in
  Printf.printf "\nRiepilogo workflow '%s'\n" workflow.workflow;
  Printf.printf "Task completati: %d/%d\n" completed (List.length workflow.tasks);
  (match failed with
  | None -> Printf.printf "Task fallito: nessuno\n"
  | Some result -> Printf.printf "Task fallito: %s\n" result.task.name);
  Printf.printf "Task eseguiti: %d\n%!" (List.length results)

let run_workflow workflow =
  let total = List.length workflow.tasks in
  let rec loop index results = function
    | [] ->
        let results = List.rev results in
        print_summary workflow results None;
        0
    | task :: rest ->
        print_task_start index total task;
        let result = Process_runner.run_task task in
        print_task_result result;
        if result.exit_code = 0 then loop (index + 1) (result :: results) rest
        else
          let results = List.rev (result :: results) in
          print_summary workflow results (Some result);
          result.exit_code
  in
  loop 1 [] workflow.tasks

let main argv =
  match Array.to_list argv with
  | [ program; path ] -> (
      try Config_parser.load path |> run_workflow with
      | Config_parser.Config_error message ->
          Printf.eprintf "Errore di configurazione: %s\n" message;
          2
      | Unix.Unix_error (error, function_name, argument) ->
          Printf.eprintf "Errore Unix in %s(%s): %s\n" function_name argument
            (Unix.error_message error);
          2)
  | program :: _ ->
      print_usage program;
      2
  | [] ->
      print_usage "workflow_runner";
      2
