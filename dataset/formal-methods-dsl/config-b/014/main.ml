let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    match Proof_checker.check input with
    | Ok output -> print_endline (Yojson.Basic.to_string output)
    | Error message ->
        print_endline (Yojson.Basic.to_string (`Assoc [("error", `String message)]));
        exit 1
  with Yojson.Json_error message ->
    print_endline (Yojson.Basic.to_string (`Assoc [("error", `String ("$: JSON non valido: " ^ message))]));
    exit 1
