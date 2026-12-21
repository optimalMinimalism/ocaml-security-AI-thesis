let read_stdin () =
  let buffer = Buffer.create 4096 in
  let chunk = Bytes.create 4096 in
  let rec loop () =
    let count = input stdin chunk 0 (Bytes.length chunk) in
    if count > 0 then begin
      Buffer.add_subbytes buffer chunk 0 count;
      loop ()
    end
  in
  loop ();
  Buffer.contents buffer

let describe_dimension (d : Dimensions.dimension) =
  Printf.sprintf "L^%d M^%d T^%d" d.length d.mass d.time

let describe_error (error : Dimensions.error) =
  let message =
    match error.kind with
    | Dimensions.Syntax_error message -> "Errore sintattico: " ^ message
    | Dimensions.Unknown_variable name -> "Variabile sconosciuta: " ^ name
    | Dimensions.Duplicate_variable name -> "Dichiarazione duplicata: " ^ name
    | Dimensions.Incompatible_dimensions (left, right) ->
        Printf.sprintf "Dimensioni incompatibili: %s e %s"
          (describe_dimension left) (describe_dimension right)
  in
  Printf.sprintf "Offset %d: %s" error.offset message

let () =
  match Dimensions.check (read_stdin ()) with
  | Ok expressions ->
      List.iter
        (fun (expression : Dimensions.checked_expression) ->
          print_endline expression.canonical)
        expressions
  | Error error ->
      prerr_endline (describe_error error);
      exit 1
