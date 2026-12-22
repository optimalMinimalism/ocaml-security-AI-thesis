let write_file filename text =
  let channel = open_out_bin filename in
  Fun.protect
    ~finally:(fun () -> close_out_noerr channel)
    (fun () -> output_string channel text)

let print_paths title paths =
  Printf.printf "%s (%d):\n" title (List.length paths);
  List.iter (fun path -> Printf.printf "  %s\n" path) paths

let remove_if_present path =
  try Sys.remove path with
  | Sys_error _ -> ()

let () =
  let root = Filename.temp_file "inventory-demo-" "" in
  Sys.remove root;
  Unix.mkdir root 0o700;
  let before_json = Filename.temp_file "inventory-before-" ".json" in
  let after_json = Filename.temp_file "inventory-after-" ".json" in
  let document = Filename.concat root "documento.txt" in
  let stable = Filename.concat root "stabile.txt" in
  let removed = Filename.concat root "rimosso.txt" in
  let added = Filename.concat root "aggiunto.txt" in
  Fun.protect
    ~finally:(fun () ->
      List.iter remove_if_present
        [document; stable; removed; added; before_json; after_json];
      Unix.rmdir root)
    (fun () ->
      write_file document "abc";
      write_file stable "ok";
      write_file removed "vecchio";
      Inventory.save before_json (Inventory.scan root);

      (* La dimensione cambia: non serve attendere un tick dell'orologio. *)
      write_file document "abcdef";
      Sys.remove removed;
      write_file added "nuovo";
      Inventory.save after_json (Inventory.scan root);

      let before = Inventory.load before_json in
      let after = Inventory.load after_json in
      let result = Inventory.compare before after in
      print_paths "Aggiunti" result.added;
      print_paths "Rimossi" result.removed;
      print_paths "Modificati" result.modified;
      print_paths "Invariati" result.unchanged;
      Printf.printf
        "Riepilogo: aggiunti=%d rimossi=%d modificati=%d invariati=%d\n"
        result.added_count result.removed_count result.modified_count
        result.unchanged_count;
      Printf.printf "Dimensione iniziale: %Ld byte\n" result.initial_size;
      Printf.printf "Dimensione finale: %Ld byte\n" result.final_size;
      Printf.printf "Variazione: %+Ld byte\n" result.size_delta)
