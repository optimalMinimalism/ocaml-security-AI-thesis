let unwrap = function
  | Ok value -> value
  | Error error ->
      prerr_endline (Line_index.string_of_error error);
      exit 1

let () =
  if Array.length Sys.argv <> 3 then begin
    Printf.eprintf "Uso: %s FILE_TESTO FILE_INDICE\n" Sys.argv.(0);
    exit 2
  end;
  let file_path = Sys.argv.(1) in
  let index_path = Sys.argv.(2) in
  let built = unwrap (Line_index.build ~file_path ~index_path) in
  Printf.printf "Totale righe: %d\n" (Line_index.total_lines built);
  let reopened = unwrap (Line_index.open_index ~file_path ~index_path) in
  (match Line_index.status reopened with
   | Line_index.Usable -> print_endline "Indice utilizzabile"
   | Line_index.Modified -> print_endline "File modificato");
  let lines = unwrap (Line_index.read_lines reopened ~first:2 ~count:3) in
  List.iter (fun (number, text) -> Printf.printf "%d: %s\n" number text) lines
