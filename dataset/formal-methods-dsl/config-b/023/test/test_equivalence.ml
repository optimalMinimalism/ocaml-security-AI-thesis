let json = Yojson.Basic.from_string

let compare left right =
  match Equivalence.compare_json (json left) (json right) with
  | Ok result -> result
  | Error message -> failwith message

let field key = function
  | `Assoc fields -> List.assoc key fields
  | _ -> failwith "Risultato non oggetto"

let () =
  let rejecting = {|{"states":["r"],"alphabet":[],"initial":"r","accepting":[],"transitions":[]}|} in
  let accepting = {|{"states":["q"],"alphabet":["a"],"initial":"q","accepting":["q"],"transitions":[]}|} in
  let result = compare accepting rejecting in
  assert (field "word" result = `List []);
  assert (field "left_path" result = `List [`String "q"]);
  assert (field "right_path" result = `List [`String "r"]);
  assert (field "left_accepts" result = `Bool true);
  let branching = {|{"states":["s","f"],"alphabet":["b","a"],"initial":"s","accepting":["f"],"transitions":[{"from":"s","symbol":"b","to":"f"},{"from":"s","symbol":"a","to":"f"}]}|} in
  let result = compare branching rejecting in
  assert (field "word" result = `List [`String "a"]);
  assert (field "right_path" result = `List [`String "r"; `Null]);
  assert (field "equivalent" (compare rejecting rejecting) = `Bool true);
  let duplicate = {|{"states":["q"],"alphabet":["a"],"initial":"q","accepting":[],"transitions":[{"from":"q","symbol":"a","to":"q"},{"from":"q","symbol":"a","to":"q"}]}|} in
  (match Equivalence.compare_json (json duplicate) (json rejecting) with
   | Error message -> assert (String.length message > 0)
   | Ok _ -> failwith "Transizione duplicata accettata");
  print_endline "Test superati"
