let print_class label count paths =
  Printf.printf "%s (%d):\n" label count;
  List.iter (fun path -> Printf.printf "  %s\n" path) paths

let () =
  if Array.length Sys.argv <> 4 then begin
    Printf.eprintf "Usage: %s scan DIRECTORY SNAPSHOT.json | %s compare BEFORE.json AFTER.json\n" Sys.argv.(0) Sys.argv.(0);
    exit 2
  end;
  match Sys.argv.(1) with
  | "scan" -> Inventory.save Sys.argv.(3) (Inventory.scan Sys.argv.(2))
  | "compare" ->
      let before = Inventory.load Sys.argv.(2) in
      let after = Inventory.load Sys.argv.(3) in
      let result = Inventory.compare before after in
      print_class "Added" result.added_count result.added;
      print_class "Removed" result.removed_count result.removed;
      print_class "Modified" result.modified_count result.modified;
      print_class "Unchanged" result.unchanged_count result.unchanged;
      Printf.printf "Size delta: %Ld bytes\n" result.size_delta
  | _ ->
      Printf.eprintf "Unknown command: %s\n" Sys.argv.(1);
      exit 2
