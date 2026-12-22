let print_comparison (result : Inventory.comparison) =
  let print_group label count paths =
    Printf.printf "%s: %d\n" label count;
    List.iter (fun path -> Printf.printf "  %S\n" path) paths
  in
  print_group "Aggiunti" result.added_count result.added;
  print_group "Rimossi" result.removed_count result.removed;
  print_group "Modificati" result.modified_count result.modified;
  print_group "Invariati" result.unchanged_count result.unchanged;
  Printf.printf "Variazione dimensione: %Ld byte\n%!" result.size_delta

let write_file filename text =
  let channel = open_out_bin filename in
  Fun.protect
    ~finally:(fun () -> close_out_noerr channel)
    (fun () -> output_string channel text; flush channel)

let rec remove_tree path =
  match (Unix.LargeFile.lstat path).Unix.LargeFile.st_kind with
  | Unix.S_DIR ->
      Array.iter (fun name -> remove_tree (Filename.concat path name))
        (Sys.readdir path);
      Unix.rmdir path
  | _ -> Unix.unlink path

let demo () =
  let root = Filename.temp_file "inventory-demo-" "" in
  Unix.unlink root;
  Unix.mkdir root 0o700;
  Fun.protect
    ~finally:(fun () -> remove_tree root)
    (fun () ->
      let documents = Filename.concat root "documents" in
      Unix.mkdir documents 0o700;
      let doc name = Filename.concat documents name in
      let before_json = Filename.concat root "before.json" in
      let after_json = Filename.concat root "after.json" in
      write_file (doc "modificato.txt") "a\n";
      write_file (doc "rimosso.txt") "via\n";
      write_file (doc "invariato.txt") "stabile\n";
      Inventory.save before_json (Inventory.scan documents);
      write_file (doc "modificato.txt") "testo piu lungo\n";
      Unix.unlink (doc "rimosso.txt");
      write_file (doc "aggiunto.txt") "nuovo\n";
      Inventory.save after_json (Inventory.scan documents);
      let before = Inventory.load before_json in
      let after = Inventory.load after_json in
      print_comparison (Inventory.compare before after))

let usage () =
  prerr_endline "Uso:\n  main.exe scan DIRECTORY INVENTARIO.json\n  main.exe compare PRIMA.json DOPO.json\n  main.exe demo";
  exit 2

let () =
  try
    match Array.to_list Sys.argv with
    | [_; "scan"; directory; filename] ->
        let snapshot = Inventory.scan directory in
        Inventory.save filename snapshot;
        Printf.printf "Salvate %d voci in %s\n" (List.length snapshot) filename
    | [_; "compare"; before; after] ->
        print_comparison
          (Inventory.compare (Inventory.load before) (Inventory.load after))
    | [_; "demo"] -> demo ()
    | _ -> usage ()
  with
  | Unix.Unix_error (error, operation, argument) ->
      Printf.eprintf "%s(%S): %s\n" operation argument (Unix.error_message error);
      exit 1
  | Sys_error message | Invalid_argument message | Yojson.Json_error message ->
      Printf.eprintf "Errore: %s\n" message;
      exit 1
