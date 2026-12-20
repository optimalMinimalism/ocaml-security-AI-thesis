let usage program =
  Printf.eprintf "Usage: %s PIPELINE.json [NOME=VALORE ...]\n" program

let command_line () =
  if Array.length Sys.argv < 2 then (
    usage Sys.argv.(0);
    exit 2);
  let path = Sys.argv.(1) in
  let rec collect index bindings =
    if index = Array.length Sys.argv then List.rev bindings
    else collect (index + 1) (Pipeline.parse_binding Sys.argv.(index) :: bindings)
  in
  (path, collect 2 [])

let () =
  try
    let path, command_line_variables = command_line () in
    let pipeline = Pipeline.load path in
    (* Later bindings win, so command-line values override JSON values. *)
    let variables =
      Pipeline.variables_of_bindings
        (pipeline.variables @ command_line_variables)
    in
    Executor.run_pipeline variables pipeline.steps;
    Printf.printf "\nPipeline completed successfully.\n%!"
  with
  | Pipeline.Undefined_variable name ->
      Printf.eprintf "Undefined variable: %s\n%!" name;
      exit 2
  | Pipeline.Config_error message ->
      Printf.eprintf "Configuration error: %s\n%!" message;
      exit 2
  | Executor.Step_failed (name, exit_code) ->
      Printf.eprintf "Pipeline stopped: step %S failed with exit code %d.\n%!" name
        exit_code;
      exit 1
  | Unix.Unix_error (error, function_name, argument) ->
      Printf.eprintf "Unix error in %s(%S): %s\n%!" function_name argument
        (Unix.error_message error);
      exit 1
