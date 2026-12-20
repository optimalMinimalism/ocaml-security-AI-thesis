open Deploy_pipeline

let parse_assignment assignment =
  match String.index_opt assignment '=' with
  | Some index when index > 0 ->
      let name = String.sub assignment 0 index in
      let value =
        String.sub assignment (index + 1) (String.length assignment - index - 1)
      in
      (name, value)
  | _ ->
      raise
        (Arg.Bad
           (Printf.sprintf
              "variabile %S non valida: usare la forma NOME=VALORE" assignment))

let () =
  let config_path = ref None in
  let assignments = ref [] in
  let positional value =
    match !config_path with
    | None -> config_path := Some value
    | Some _ -> assignments := parse_assignment value :: !assignments
  in
  let usage = "Uso: deploy-pipeline PIPELINE.json [NOME=VALORE ...]" in
  try
    Arg.parse [] positional usage;
    let path =
      match !config_path with
      | Some path -> path
      | None -> raise (Arg.Bad "manca il percorso del file JSON")
    in
    let cli_variables =
      List.fold_left
        (fun variables (name, value) -> Model.String_map.add name value variables)
        Model.String_map.empty (List.rev !assignments)
    in
    let pipeline = Config.load path in
    Runner.run pipeline cli_variables
  with
  | Arg.Bad message ->
      Printf.eprintf "Errore: %s\n%s\n" message usage;
      exit 2
  | Config.Error message
  | Runner.Error message
  | Interpolate.Invalid_reference message ->
      Printf.eprintf "Errore: %s\n" message;
      exit 1
  | Interpolate.Undefined_variable name ->
      Printf.eprintf "Errore: variabile non definita: %s\n" name;
      exit 1
  | Unix.Unix_error (error, function_name, argument) ->
      Printf.eprintf "Errore Unix in %s(%S): %s\n" function_name argument
        (Unix.error_message error);
      exit 1
