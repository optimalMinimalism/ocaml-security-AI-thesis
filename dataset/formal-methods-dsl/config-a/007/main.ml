let () =
  let source =
    "var distance : [1,0,0]; var duration : [0,0,1]; check (distance / duration);"
  in
  match Dimensions.check source with
  | Ok expressions ->
      List.iter (fun (item : Dimensions.checked_expression) -> print_endline item.canonical) expressions
  | Error error ->
      Printf.eprintf "Error at offset %d: %s\n" error.offset error.message;
      exit 1
