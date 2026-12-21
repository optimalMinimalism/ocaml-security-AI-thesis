let unwrap = function
  | Ok value -> value
  | Error error ->
      prerr_endline (Line_index.string_of_error error);
      exit 1

let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Usage: dune exec ./main.exe -- TEXT_FILE INDEX_FILE";
    exit 2
  end;
  let index, total =
    unwrap (Line_index.build ~text_path:Sys.argv.(1) ~index_path:Sys.argv.(2))
  in
  Printf.printf "Total lines: %d\n" total;
  let lines = unwrap (Line_index.read_lines index ~first:2 ~count:3) in
  List.iter (fun (number, text) -> Printf.printf "%d: %s\n" number text) lines
