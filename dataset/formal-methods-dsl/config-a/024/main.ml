let () =
  let input = match Array.to_list Sys.argv with
    | [_] -> Ok None
    | [_; filename] -> Ok (Some filename)
    | _ -> Error "Uso: main.exe [documento.json]"
  in
  let result = match input with
    | Error message -> Error message
    | Ok filename ->
        try
          let document = match filename with
            | None -> Yojson.Basic.from_channel stdin
            | Some path -> Yojson.Basic.from_file path
          in
          Proof_checker.check document
        with
        | Yojson.Json_error message -> Error ("$: JSON non valido: " ^ message)
        | Sys_error message -> Error message
  in
  match result with
  | Ok output ->
      print_endline (Yojson.Basic.pretty_to_string output)
  | Error message ->
      print_endline (Yojson.Basic.pretty_to_string
        (`Assoc ["error", `String message]));
      exit 1
