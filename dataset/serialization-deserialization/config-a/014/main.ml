let unwrap = function
  | Ok value -> value
  | Error (error : Formula_json.error) ->
      failwith (error.path ^ ": " ^ error.message)

let () =
  let input =
    {|{"kind":"call","name":"sum","args":[{"kind":"binary","op":"+","left":{"kind":"cell","address":"a1"},"right":{"kind":"number","value":12.5}}]}|}
  in
  let expression = unwrap (Formula_json.decode input) in
  let output = unwrap (Formula_json.encode expression) in
  print_endline output
