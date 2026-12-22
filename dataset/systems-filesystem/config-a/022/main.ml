let unwrap = function
  | Ok value -> value
  | Error error ->
      prerr_endline (Line_index.string_of_error error);
      exit 1

let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Uso: main.exe FILE_TESTO FILE_INDICE";
    exit 2
  end;
  let file_path = Sys.argv.(1) in
  let index_path = Sys.argv.(2) in
  let built = unwrap (Line_index.build ~file_path ~index_path) in
  Printf.printf "Indice salvato: %d righe\n" (Line_index.total_lines built);
  let index = unwrap (Line_index.open_index ~file_path ~index_path) in
  Printf.printf "Stato: %s\n"
    (match Line_index.status index with
     | Line_index.Usable -> "utilizzabile"
     | Line_index.Modified -> "file modificato");
  let rows = unwrap (Line_index.read_lines index ~first:2 ~count:3) in
  List.iter (fun (number, text) -> Printf.printf "%d: %s\n" number text) rows
