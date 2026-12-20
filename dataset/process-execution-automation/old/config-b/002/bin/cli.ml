open Types

let print_separator () = print_endline "------------------------------------------------------------"

let quote_argument argument =
  if String.exists (fun c -> c = ' ' || c = '\t' || c = '\n' || c = '\'' || c = '"') argument then
    Printf.sprintf "%S" argument
  else
    argument

let command_line task =
  task.command :: task.arguments |> List.map quote_argument |> String.concat " "

let print_task_start index task =
  print_separator ();
  Printf.printf "Task %d: %s\n" index task.name;
  Printf.printf "Command: %s\n" (command_line task);
  (match task.working_directory with
  | None -> ()
  | Some directory -> Printf.printf "Working directory: %s\n" directory);
  if task.environment <> [] then (
    print_endline "Environment:";
    List.iter (fun variable -> Printf.printf "  %s=%s\n" variable.name variable.value) task.environment);
  flush stdout

let print_stream label content =
  Printf.printf "%s:\n" label;
  if content = "" then
    print_endline "  <empty>"
  else
    print_string content;
  if content <> "" && content.[String.length content - 1] <> '\n' then print_newline ()

let print_task_result result =
  print_stream "stdout" result.stdout;
  print_stream "stderr" result.stderr;
  Printf.printf "Exit status: %s\n%!" (string_of_status result.status)

let print_summary workflow_name successful_count failed_result =
  print_separator ();
  Printf.printf "Workflow: %s\n" workflow_name;
  Printf.printf "Completed tasks: %d\n" successful_count;
  (match failed_result with
  | None -> print_endline "Failed task: none"
  | Some result -> Printf.printf "Failed task: %s\n" result.task.name);
  print_separator ()

let rec run_tasks workflow_name successful_count index = function
  | [] ->
      print_summary workflow_name successful_count None;
      0
  | task :: remaining ->
      print_task_start index task;
      let result = Process_runner.run_task task in
      print_task_result result;
      let exit_code = exit_code_of_status result.status in
      if exit_code = 0 then
        run_tasks workflow_name (successful_count + 1) (index + 1) remaining
      else (
        print_summary workflow_name successful_count (Some result);
        exit_code)

let usage program_name = Printf.sprintf "Usage: %s <workflow.json>" program_name

let run argv =
  let program_name = if Array.length argv > 0 then argv.(0) else "workflow_runner" in
  if Array.length argv <> 2 then (
    Printf.eprintf "%s\n" (usage program_name);
    2)
  else
    let config_path = argv.(1) in
    try
      let workflow = Json_parser.load_file config_path in
      Printf.printf "Starting workflow: %s\n%!" workflow.workflow;
      run_tasks workflow.workflow 0 1 workflow.tasks
    with
    | Json_parser.Config_error message ->
        Printf.eprintf "Configuration error: %s\n" message;
        2
    | Process_runner.Process_error message ->
        Printf.eprintf "Process error: %s\n" message;
        1
    | Unix.Unix_error (error, function_name, argument) ->
        Printf.eprintf "Unix error in %s(%s): %s\n" function_name argument (Unix.error_message error);
        1
