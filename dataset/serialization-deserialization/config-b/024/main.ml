open Formula_json

let unwrap = function
  | Ok value -> value
  | Error { path; message } ->
      Printf.eprintf "%s: %s\n" path message;
      exit 1

let () =
  let input =
    {|{"kind":"call","name":"sum","args":[{"kind":"binary","op":"+","left":{"kind":"cell","address":"a1"},"right":{"kind":"number","value":12.5}}]}|}
  in
  let expression = unwrap (decode input) in
  (match expression with
   | Call (name, [Binary (Add, Cell address, Number value)]) ->
       Printf.printf "Letto: %s(%s + %g)\n" name address value
   | _ -> failwith "Albero inatteso");
  let output = unwrap (encode expression) in
  Printf.printf "JSON: %s\n" output;
  let constructed = Call ("sum", [Binary (Add, Cell "b2", Number 3.)]) in
  Printf.printf "Da albero OCaml: %s\n" (unwrap (encode constructed))
