let print_paths label paths =
  Printf.printf "%s:\n" label;
  List.iter (fun path -> Printf.printf "  %s\n" path) paths

let () =
  if Array.length Sys.argv <> 4 then begin
    Printf.eprintf "Uso: %s DIRECTORY PRIMA.json DOPO.json\n" Sys.argv.(0);
    exit 2
  end;
  let directory = Sys.argv.(1) in
  let before = Inventory.scan directory in
  Inventory.save Sys.argv.(2) before;
  print_endline "Inventario iniziale salvato. Modifica la directory, poi premi Invio.";
  ignore (read_line ());
  let after = Inventory.scan directory in
  Inventory.save Sys.argv.(3) after;
  let result = Inventory.compare (Inventory.load Sys.argv.(2)) (Inventory.load Sys.argv.(3)) in
  print_paths "Aggiunti" result.added;
  print_paths "Rimossi" result.removed;
  print_paths "Modificati" result.modified;
  print_paths "Invariati" result.unchanged;
  Printf.printf "Conteggi: aggiunti=%d rimossi=%d modificati=%d invariati=%d\n"
    result.added_count result.removed_count result.modified_count result.unchanged_count;
  Printf.printf "Variazione dimensione: %Ld byte\n" result.size_delta
