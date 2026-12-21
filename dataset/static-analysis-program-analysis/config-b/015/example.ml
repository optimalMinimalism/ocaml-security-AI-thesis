open Symbol_index

let root = [{ id = "root"; parent = None }]
let declaration id name : declaration = { id; name; scope = "root" }
let reference id name : reference = { id; name; scope = "root" }
let reexport source source_name public_name = Reexport { source; source_name; public_name }
let local declaration_id public_name = Local { declaration_id; public_name }
let module_a = {
  name = "A"; scopes = root;
  declarations = [declaration "d1" "x"; declaration "d2" "x"];
  references = [reference "capture" "y"];
  imports = [];
  exports = [local "d1" "p"; local "d2" "p"; reexport "B" "p" "p"];
}
let module_b = {
  name = "B"; scopes = root; declarations = []; references = []; imports = [];
  exports = [reexport "A" "p" "p"];
}
let module_c = {
  name = "C"; scopes = root; declarations = [];
  references = [reference "use" "q"];
  imports = [{ source = "B"; source_name = "p"; alias = "q" }]; exports = [];
}
let show_ids xs = "[" ^ String.concat ", " xs ^ "]"
let show_resolution = function
  | Missing -> "missing" | Resolved id -> "resolved " ^ id
  | Ambiguous ids -> "ambiguous " ^ show_ids ids
let show_optional show = function None -> "absent" | Some x -> show x
let print_ref index id =
  Printf.printf "reference %s: %s\n" id (show_optional show_resolution (resolve_reference index id))
let print_exports index name =
  match exports index name with
  | None -> Printf.printf "module %s absent\n" name
  | Some entries -> List.iter (fun (n, ids) -> Printf.printf "export %s.%s = %s\n" name n (show_ids ids)) entries
let print_ref_change c =
  Printf.printf "reference change %s: %s -> %s\n" c.reference_id
    (show_optional show_resolution c.before) (show_optional show_resolution c.after)
let print_export_change c =
  Printf.printf "export change %s.%s: %s -> %s\n" c.module_name c.public_name
    (show_optional show_ids c.before_ids) (show_optional show_ids c.after_ids)
let () =
  let index = build [module_a; module_b; module_c] in
  print_exports index "A"; print_exports index "B"; print_ref index "use";
  Printf.printf "uses of d1: %s\n" (show_ids (find_uses index "d1"));
  let a2 = { module_a with declarations = [declaration "d1" "x"];
    exports = [local "d1" "p"; reexport "B" "p" "p"] } in
  let index, changes = update index (Replace a2) in
  Printf.printf "recalculated: %s\n" (show_ids changes.recalculated);
  List.iter print_ref_change changes.reference_changes;
  List.iter print_export_change changes.export_changes;
  print_ref index "use";
  Printf.printf "uses of d1: %s\n" (show_ids (find_uses index "d1"));
  let preview = preview_rename index "d1" "y" in
  List.iter (function
    | Declaration_text (id, old_name, new_name) -> Printf.printf "declaration text %s: %s -> %s\n" id old_name new_name
    | Reference_text (id, old_name, new_name) -> Printf.printf "reference text %s: %s -> %s\n" id old_name new_name) preview.text_changes;
  List.iter print_ref_change preview.reference_changes;
  Printf.printf "diagnostics: %d\n" (List.length (diagnostics index))
