let read_all channel =
  let buffer = Buffer.create 256 in
  (try
     while true do
       Buffer.add_channel buffer channel 1
     done
   with End_of_file -> ());
  Buffer.contents buffer

let () =
  let source = read_all stdin in
  match Dimensions.check source with
  | Ok expressions ->
      List.iter (fun (item : Dimensions.checked_expression) -> print_endline item.canonical) expressions
  | Error error ->
      Printf.eprintf "Errore all'offset %d: %s\n" error.offset error.message;
      exit 1
