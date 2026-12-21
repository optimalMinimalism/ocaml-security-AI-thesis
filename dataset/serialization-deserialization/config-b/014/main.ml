open Formula_json

let or_exit = function
  | Ok value -> value
  | Error { path; message } ->
      Printf.eprintf "%s: %s\n" path message;
      exit 1

let () =
  (* Run with: dune exec ./main.exe *)
  let input =
    {|{"kind":"call","name":"sum","args":[{"kind":"binary","op":"+","left":{"kind":"cell","address":"a1"},"right":{"kind":"number","value":12.5}}]}|}
  in
  let expression = or_exit (decode input) in
  let output = or_exit (encode expression) in
  print_endline output
