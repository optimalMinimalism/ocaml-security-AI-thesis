let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    match Proof_checker.check input with
    | Ok output -> Yojson.Basic.pretty_to_channel stdout output; print_newline ()
    | Error message -> prerr_endline message; exit 1
  with Yojson.Json_error message ->
    prerr_endline ("JSON non valido: " ^ message);
    exit 1
