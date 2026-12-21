open Symbol_index
let root = [{ scope_id = "root"; parent = None }]
let m module_name declarations references imports exports = { module_name; scopes = root; declarations; references; imports; exports }
let d declaration_id name = { declaration_id; name; scope = "root" }
let r reference_id name = { reference_id; name; scope = "root" }
let show = function None -> "<removed>" | Some Missing -> "missing" | Some (Resolved id) -> id | Some (Ambiguous ids) -> "ambiguous(" ^ String.concat "," ids ^ ")"
let changes xs = List.iter (fun c -> Printf.printf "reference %s: %s -> %s\n" c.reference_id (show c.before) (show c.after)) xs
let () =
  let a = m "A" [d "d1" "x"; d "d2" "x"] [r "r1" "x"; r "r2" "y"] [] [Local ("d1", "x"); Local ("d2", "x"); Reexport ("B", "x", "x")] in
  let b = m "B" [] [] [] [Reexport ("A", "x", "x")] in
  let c = m "C" [] [r "r3" "x"] [{ source = "B"; exported_name = "x"; alias = "x" }] [] in
  let index = build [a; b; c] in
  Printf.printf "r3: %s\n" (show (resolve_reference index "r3"));
  List.iter (fun (n, ids) -> Printf.printf "B exports %s: %s\n" n (String.concat "," ids)) (exports index "B");
  let a2 = { a with declarations = [d "d1" "x"]; exports = [Local ("d1", "x"); Reexport ("B", "x", "x")] } in
  let index, result = update index (Replace a2) in
  Printf.printf "recalculated: %s\n" (String.concat "," result.recalculated);
  changes result.reference_changes;
  List.iter (fun e -> Printf.printf "export %s.%s: [%s] -> [%s]\n" e.module_name e.public_name (String.concat "," e.before_ids) (String.concat "," e.after_ids)) result.export_changes;
  Printf.printf "uses d1: %s\n" (String.concat "," (find_uses index "d1"));
  match preview_rename index "d1" "y" with
  | None -> ()
  | Some p ->
    List.iter (function Declaration_text (id, old, name) -> Printf.printf "declaration %s: %s -> %s\n" id old name | Reference_text (id, old, name) -> Printf.printf "text %s: %s -> %s\n" id old name) p.text_changes;
    changes p.resolution_changes
