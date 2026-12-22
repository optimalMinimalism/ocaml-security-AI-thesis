open Symbol_index

let root : scope = { scope_id = "root"; parent = None }
let decl id name : declaration = { declaration_id = id; name; scope = "root" }
let reference id name : reference = { reference_id = id; name; scope = "root" }
let local id public_name = Local { declaration_id = id; public_name }
let reexport source_module source_name public_name =
  Reexport { source_module; source_name; public_name }
let import source_module source_name alias : import = { source_module; source_name; alias }

(* A.x and B.x form a cycle, fed by A.d and initially also B.d. *)
let a : module_tree = {
  module_name = "A"; scopes = [root];
  declarations = [decl "A.d" "seed"];
  references = []; imports = [];
  exports = [local "A.d" "x"; reexport "B" "x" "x"];
}
let b : module_tree = {
  module_name = "B"; scopes = [root];
  declarations = [decl "B.d" "other"];
  references = []; imports = [];
  exports = [local "B.d" "x"; reexport "A" "x" "x"];
}
let c : module_tree = {
  module_name = "C"; scopes = [root];
  declarations = [decl "C.local" "old"];
  references = [reference "C.import" "incoming";
                reference "C.use" "old";
                reference "C.capture" "new"];
  imports = [import "B" "x" "incoming"];
  exports = [];
}

let ids xs = "[" ^ String.concat "," xs ^ "]"
let state = function
  | Missing -> "missing"
  | Resolved id -> "resolved(" ^ id ^ ")"
  | Ambiguous xs -> "ambiguous" ^ ids xs
let optional f = function None -> "<absent>" | Some x -> f x

let print_changes (changes : changes) =
  List.iter (fun (d : reference_change) ->
      Printf.printf "  reference %s: %s -> %s\n" d.reference_id
        (optional state d.before) (optional state d.after)) changes.reference_changes;
  List.iter (fun (d : export_change) ->
      Printf.printf "  export %s.%s: %s -> %s\n" d.module_name d.public_name
        (optional ids d.before) (optional ids d.after)) changes.export_changes

let print_diagnostics index =
  List.iter (fun (d : diagnostic) ->
      let site = match d.site with
        | Import_site n -> "import " ^ string_of_int n
        | Reexport_site n -> "reexport " ^ string_of_int n
        | Reference_site id -> "reference " ^ id in
      let reason = match d.reason with
        | Missing_module name -> "missing module " ^ name
        | Empty_export (m, n) -> "empty export " ^ m ^ "." ^ n
        | Unresolved_reference -> "unresolved"
        | Ambiguous_reference candidates -> "ambiguous " ^ ids candidates in
      Printf.printf "  diagnostic %s / %s: %s\n" d.module_name site reason)
    (diagnostics index)

let print_index index =
  List.iter (fun name ->
      match export_table index name with
      | None -> ()
      | Some table -> List.iter (fun (public_name, candidates) ->
          Printf.printf "  %s.%s = %s\n" name public_name (ids candidates)) table)
    ["A"; "B"; "C"];
  List.iter (fun id ->
      Printf.printf "  %s = %s\n" id (optional state (resolve_reference index id)))
    ["C.capture"; "C.import"; "C.use"];
  List.iter (fun id -> Printf.printf "  uses(%s) = %s\n" id (ids (find_uses index id)))
    ["A.d"; "B.d"; "C.local"];
  print_diagnostics index

let () =
  let initial = build [c; b; a] in
  print_endline "INITIAL (cyclic exports, two candidates):";
  print_index initial;
  (* Removing the local seed from B must remove B.d throughout the cycle. *)
  let b_without_seed = { b with declarations = []; exports = [reexport "A" "x" "x"] } in
  let result = update initial (Replace b_without_seed) in
  Printf.printf "\nUPDATE; recomputed = %s\n" (ids result.recomputed_modules);
  print_changes result.changes;
  print_index result.index;
  (* C.capture was missing and is not edited. Renaming C.local captures it. *)
  let preview = preview_rename result.index "C.local" "new" in
  print_endline "\nRENAME PREVIEW:";
  List.iter (fun (e : text_edit) ->
      let target = match e.target with
        | Declaration id -> "declaration " ^ id
        | Reference id -> "reference " ^ id in
      Printf.printf "  edit %s / %s: %s -> %s\n"
        e.module_name target e.old_name e.new_name) preview.edits;
  print_changes preview.changes;
  Printf.printf "  preview diagnostics: %d\n" (List.length preview.diagnostics);
  Printf.printf "  original C.capture remains %s\n"
    (optional state (resolve_reference result.index "C.capture"))
