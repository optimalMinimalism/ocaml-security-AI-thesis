let read_all channel =
  let buffer = Buffer.create 256 in
  let chunk = Bytes.create 4096 in
  let rec loop () =
    let count = input channel chunk 0 (Bytes.length chunk) in
    if count > 0 then begin
      Buffer.add_subbytes buffer chunk 0 count;
      loop ()
    end
  in
  loop ();
  Buffer.contents buffer

let show_dimension (d : Dimensions.dimension) =
  Printf.sprintf "L^%d M^%d T^%d" d.length d.mass d.time

let error_message (error : Dimensions.error) =
  match error.kind with
  | Dimensions.Syntax_error message -> message
  | Dimensions.Unknown_variable name -> "Variabile sconosciuta: " ^ name
  | Dimensions.Duplicate_variable name -> "Dichiarazione duplicata: " ^ name
  | Dimensions.Incompatible_dimensions (left, right) ->
      Printf.sprintf "Dimensioni incompatibili: %s e %s"
        (show_dimension left) (show_dimension right)

let () =
  let source = read_all stdin in
  match Dimensions.check source with
  | Ok expressions ->
      List.iter
        (fun (item : Dimensions.checked_expression) -> print_endline item.canonical)
        expressions
  | Error error ->
      Printf.eprintf "Errore all'offset %d: %s\n" error.offset (error_message error);
      exit 1
