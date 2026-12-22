open Symbol_index

let state = function
  | Missing -> "missing"
  | Resolved id -> "resolved(" ^ id ^ ")"
  | Ambiguous ids -> "ambiguous(" ^ String.concat "," ids ^ ")"
let optional f = function None -> "<absent>" | Some x -> f x
let ids xs = "{" ^ String.concat "," xs ^ "}"
let print_changes (c : changes) =
  List.iter (fun (r : reference_change) ->
    Printf.printf "  reference %s: %s -> %s\n" r.reference_id
      (optional state r.before) (optional state r.after)) c.reference_changes;
  List.iter (fun (e : export_change) ->
    Printf.printf "  export %s.%s: %s -> %s\n" e.module_name e.public_name
      (optional ids e.before_candidates) (optional ids e.after_candidates))
    c.export_changes
let print_diagnostics ds =
  List.iter (function
    | Reference_issue d -> Printf.printf "  diagnostic %s/%s: %s\n"
        d.module_name d.reference_id (state d.state)
    | Empty_import d -> Printf.printf "  empty import %s: %s.%s as %s\n"
        d.module_name d.source d.exported d.alias
    | Empty_reexport d -> Printf.printf "  empty reexport %s: %s.%s as %s\n"
        d.module_name d.source d.source_name d.public_name) ds
let root = { scope_id = "root"; parent = None }
let a = {
  module_name = "A"; scopes = [root];
  declarations = [
    { declaration_id = "a.x"; name = "x"; scope = "root" };
    { declaration_id = "a.y"; name = "y"; scope = "root" }];
  references = [
    { reference_id = "a.rx"; name = "x"; scope = "root" };
    { reference_id = "a.ry"; name = "y"; scope = "root" }];
  imports = [];
  exports = [
    Local { declaration_id = "a.x"; public_name = "shared" };
    Reexport { source = "B"; source_name = "shared"; public_name = "shared" }];
}
let b = {
  module_name = "B"; scopes = [root];
  declarations = [{ declaration_id = "b.x"; name = "x"; scope = "root" }];
  references = []; imports = [];
  exports = [
    Local { declaration_id = "b.x"; public_name = "shared" };
    Reexport { source = "A"; source_name = "shared"; public_name = "shared" }];
}
let c = {
  module_name = "C"; scopes = [root]; declarations = [];
  references = [{ reference_id = "c.r"; name = "item"; scope = "root" }];
  imports = [{ source = "B"; exported = "shared"; alias = "item" }];
  exports = [];
}
let query index =
  List.iter (fun name ->
    match export_table index name with
    | None -> ()
    | Some table -> List.iter (fun (public, candidates) ->
        Printf.printf "%s.%s = %s\n" name public (ids candidates)) table)
    ["A"; "B"; "C"];
  List.iter (fun rid -> Printf.printf "%s = %s\n" rid
    (optional state (resolve_reference index rid))) ["a.rx"; "a.ry"; "c.r"];
  Printf.printf "uses(a.x) = %s\n" (ids (find_uses index "a.x"));
  print_diagnostics (diagnostics index)
let () =
  let index = build [c; b; a] in
  print_endline "Initial: cycle A <-> B contains two candidates";
  query index;
  (* Remove B's local seed while preserving both reexport edges. *)
  let b_without_seed = { b with declarations = [];
    exports = [Reexport {
      source = "A"; source_name = "shared"; public_name = "shared" }] } in
  let result = update index (Replace b_without_seed) in
  Printf.printf "Recalculated: %s\n" (String.concat "," result.recalculated_modules);
  print_changes result.changes;
  query result.index;
  (* a.ry is not edited, but becomes ambiguous when x is renamed to y.
     c.r is edited from item to y because it currently resolves to a.x;
     the explicit import alias remains item, so c.r becomes missing. *)
  let preview = preview_rename result.index "a.x" "y" in
  print_endline "Rename preview:";
  List.iter (fun (e : text_edit) ->
    let target = match e.target with
      | Declaration id -> "declaration " ^ id
      | Reference id -> "reference " ^ id in
    Printf.printf "  %s/%s: %s -> %s\n"
      e.module_name target e.old_name e.new_name) preview.edits;
  print_changes preview.changes;
  print_diagnostics preview.diagnostics;
  print_endline "Current index remains unchanged:";
  query result.index
