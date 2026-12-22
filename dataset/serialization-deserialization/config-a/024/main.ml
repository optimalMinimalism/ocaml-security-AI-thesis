open Formula_json

let unwrap = function
  | Ok value -> value
  | Error { path; message } ->
      Printf.eprintf "%s: %s\n" path message;
      exit 1

let () =
  (* JSON -> albero -> JSON: una chiamata con un'operazione binaria. *)
  let input =
    {|{"kind":"call","name":"sum","args":[{"kind":"binary","op":"+","left":{"kind":"cell","address":"a1"},"right":{"kind":"number","value":12.5}}]}|}
  in
  let decoded = unwrap (decode input) in
  print_endline (unwrap (encode decoded));
  (* Anche un albero costruito direttamente viene normalizzato in scrittura. *)
  let tree = Call ("sum", [Binary (Add, Cell "a1", Number 12.5)]) in
  let encoded = unwrap (encode tree) in
  let round_trip = unwrap (decode encoded) in
  match round_trip with
  | Call ("SUM", [Binary (Add, Cell "A1", Number x)]) when x = 12.5 ->
      print_endline "Conversione in entrambe le direzioni riuscita."
  | _ -> failwith "Risultato inatteso"
