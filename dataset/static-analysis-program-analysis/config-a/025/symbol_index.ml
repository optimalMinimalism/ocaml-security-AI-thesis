module M = Map.Make (String)
module S = Set.Make (String)

type scope = { scope_id : string; parent : string option }
type declaration = { declaration_id : string; name : string; scope : string }
type reference = { reference_id : string; name : string; scope : string }
type import = { source : string; exported : string; alias : string }
type export =
  | Local of { declaration_id : string; public_name : string }
  | Reexport of { source : string; source_name : string; public_name : string }
type module_tree = {
  module_name : string; scopes : scope list; declarations : declaration list;
  references : reference list; imports : import list; exports : export list;
}
type resolution = Missing | Resolved of string | Ambiguous of string list
type diagnostic =
  | Reference_issue of {
      module_name : string; reference_id : string; state : resolution
    }
  | Empty_import of {
      module_name : string; source : string; exported : string; alias : string
    }
  | Empty_reexport of {
      module_name : string; source : string; source_name : string;
      public_name : string
    }
type reference_change = {
  reference_id : string; before : resolution option; after : resolution option;
}
type export_change = {
  module_name : string; public_name : string;
  before_candidates : string list option; after_candidates : string list option;
}
type changes = {
  reference_changes : reference_change list; export_changes : export_change list;
}
type update = Add of module_tree | Replace of module_tree | Remove of string
type module_result = {
  references_result : resolution M.t;
  diagnostics_result : diagnostic list;
}
type t = {
  trees : module_tree M.t;
  exports_result : S.t M.t M.t;
  results : module_result M.t;
  references_all : resolution M.t;
  uses : S.t M.t;
}
type update_result = {
  index : t; recalculated_modules : string list; changes : changes;
}
type edit_target = Declaration of string | Reference of string
type text_edit = {
  module_name : string; target : edit_target; old_name : string; new_name : string;
}
type rename_preview = {
  edits : text_edit list; changes : changes; diagnostics : diagnostic list;
}

let get_set key map = Option.value (M.find_opt key map) ~default:S.empty
let get_table key map = Option.value (M.find_opt key map) ~default:M.empty
let candidates tables source name = get_set name (get_table source tables)
let add_candidates name ids table =
  M.add name (S.union ids (get_set name table)) table
let classify ids =
  match S.elements ids with
  | [] -> Missing
  | [id] -> Resolved id
  | ids -> Ambiguous ids

let dependencies (tree : module_tree) =
  let deps = List.fold_left (fun s (i : import) -> S.add i.source s)
      S.empty tree.imports in
  List.fold_left (fun s -> function
    | Local _ -> s
    | Reexport e -> S.add e.source s) deps tree.exports

(* The closure uses both graphs, including edges to absent source modules. *)
let affected old_trees new_trees changed =
  let rec loop region =
    let extend trees acc = M.fold (fun name tree acc ->
      if S.is_empty (S.inter region (dependencies tree)) then acc
      else S.add name acc) trees acc in
    let next = extend new_trees (extend old_trees region) in
    if S.equal region next then region else loop next
  in loop (S.singleton changed)

let empty_exports (tree : module_tree) =
  List.fold_left (fun table -> function
    | Local e -> M.add e.public_name S.empty table
    | Reexport e -> M.add e.public_name S.empty table) M.empty tree.exports

let solve_exports trees previous region =
  let initial = S.fold (fun name tables ->
    match M.find_opt name trees with
    | None -> M.remove name tables
    | Some tree -> M.add name (empty_exports tree) tables) region previous in
  let rec loop tables =
    let next = S.fold (fun name acc ->
      match M.find_opt name trees with
      | None -> acc
      | Some tree ->
          let table = List.fold_left (fun table -> function
            | Local e -> add_candidates e.public_name
                (S.singleton e.declaration_id) table
            | Reexport e -> add_candidates e.public_name
                (candidates tables e.source e.source_name) table)
              (empty_exports tree) tree.exports in
          M.add name table acc) region tables in
    if M.equal (M.equal S.equal) tables next then next else loop next
  in loop initial

let solve_module tables (tree : module_tree) =
  let parents = List.fold_left (fun m (s : scope) ->
    M.add s.scope_id s.parent m) M.empty tree.scopes in
  let locals = List.fold_left (fun m (d : declaration) ->
    let names = get_table d.scope m in
    M.add d.scope (add_candidates d.name (S.singleton d.declaration_id) names) m)
      M.empty tree.declarations in
  let imports = List.fold_left (fun m (i : import) ->
    add_candidates i.alias (candidates tables i.source i.exported) m)
      M.empty tree.imports in
  let rec lexical scope name =
    let ids = get_set name (get_table scope locals) in
    if not (S.is_empty ids) then ids
    else match M.find scope parents with
      | Some parent -> lexical parent name
      | None -> get_set name imports
  in
  let refs, issues = List.fold_left (fun (refs, issues) (r : reference) ->
    let state = classify (lexical r.scope r.name) in
    let issues = match state with
      | Resolved _ -> issues
      | _ -> Reference_issue {
          module_name = tree.module_name; reference_id = r.reference_id; state
        } :: issues in
    M.add r.reference_id state refs, issues) (M.empty, []) tree.references in
  let issues = List.fold_left (fun ds (i : import) ->
    if S.is_empty (candidates tables i.source i.exported) then
      Empty_import { module_name = tree.module_name; source = i.source;
                     exported = i.exported; alias = i.alias } :: ds
    else ds) issues tree.imports in
  let issues = List.fold_left (fun ds -> function
    | Local _ -> ds
    | Reexport e ->
        if S.is_empty (candidates tables e.source e.source_name) then
          Empty_reexport { module_name = tree.module_name; source = e.source;
            source_name = e.source_name; public_name = e.public_name } :: ds
        else ds) issues tree.exports in
  { references_result = refs; diagnostics_result = List.sort compare issues }

let assemble trees exports_result results =
  let references_all = M.fold (fun _ result acc ->
    M.union (fun _ _ right -> Some right) acc result.references_result)
      results M.empty in
  let uses = M.fold (fun rid state acc -> match state with
    | Resolved did -> M.add did (S.add rid (get_set did acc)) acc
    | _ -> acc) references_all M.empty in
  { trees; exports_result; results; references_all; uses }

let recalculate trees previous_exports previous_results region =
  let exports = solve_exports trees previous_exports region in
  let results = S.fold (fun name acc ->
    match M.find_opt name trees with
    | None -> M.remove name acc
    | Some tree -> M.add name (solve_module exports tree) acc)
      region previous_results in
  assemble trees exports results

let build (modules : module_tree list) =
  let trees = List.fold_left (fun acc tree ->
    if M.mem tree.module_name acc then invalid_arg "duplicate module name";
    M.add tree.module_name tree acc) M.empty modules in
  let region = M.fold (fun name _ s -> S.add name s) trees S.empty in
  recalculate trees M.empty M.empty region

let resolve_reference t id = M.find_opt id t.references_all
let find_uses t id = S.elements (get_set id t.uses)
let export_table t name =
  Option.map (fun table -> List.map (fun (n, ids) -> n, S.elements ids)
    (M.bindings table)) (M.find_opt name t.exports_result)
let diagnostics t =
  M.fold (fun _ r acc -> List.rev_append r.diagnostics_result acc)
    t.results [] |> List.sort compare

let keys a b =
  let add map set = M.fold (fun k _ s -> S.add k s) map set in
  add b (add a S.empty)

let difference old_index new_index =
  let reference_changes = S.fold (fun id acc ->
    let before = M.find_opt id old_index.references_all in
    let after = M.find_opt id new_index.references_all in
    if before = after then acc
    else { reference_id = id; before; after } :: acc)
      (keys old_index.references_all new_index.references_all) []
      |> List.rev in
  let export_changes = S.fold (fun name acc ->
    let old_table = get_table name old_index.exports_result in
    let new_table = get_table name new_index.exports_result in
    S.fold (fun public_name acc ->
      let before_candidates = Option.map S.elements
          (M.find_opt public_name old_table) in
      let after_candidates = Option.map S.elements
          (M.find_opt public_name new_table) in
      if before_candidates = after_candidates then acc
      else { module_name = name; public_name;
             before_candidates; after_candidates } :: acc)
      (keys old_table new_table) acc)
      (keys old_index.exports_result new_index.exports_result) []
      |> List.rev in
  { reference_changes; export_changes }

let update t operation =
  let name, trees = match operation with
    | Add tree ->
        if M.mem tree.module_name t.trees then invalid_arg "Add: present module";
        tree.module_name, M.add tree.module_name tree t.trees
    | Replace tree ->
        if not (M.mem tree.module_name t.trees) then
          invalid_arg "Replace: absent module";
        tree.module_name, M.add tree.module_name tree t.trees
    | Remove name ->
        if not (M.mem name t.trees) then invalid_arg "Remove: absent module";
        name, M.remove name t.trees in
  let region = affected t.trees trees name in
  let index = recalculate trees t.exports_result t.results region in
  { index; recalculated_modules = S.elements region;
    changes = difference t index }

let preview_rename t declaration_id new_name =
  let found = ref false in
  let edits = ref [] in
  let modules = M.bindings t.trees |> List.map (fun (_, tree) ->
    let declarations = List.map (fun (d : declaration) ->
      if d.declaration_id <> declaration_id then d else begin
        found := true;
        if d.name <> new_name then edits := {
          module_name = tree.module_name; target = Declaration declaration_id;
          old_name = d.name; new_name } :: !edits;
        { d with name = new_name }
      end) tree.declarations in
    let references = List.map (fun (r : reference) ->
      if resolve_reference t r.reference_id = Some (Resolved declaration_id) then begin
        if r.name <> new_name then edits := {
          module_name = tree.module_name; target = Reference r.reference_id;
          old_name = r.name; new_name } :: !edits;
        { r with name = new_name }
      end else r) tree.references in
    { tree with declarations; references }) in
  if not !found then invalid_arg "preview_rename: unknown declaration";
  let temporary = build modules in
  { edits = List.sort compare !edits;
    changes = difference t temporary;
    diagnostics = diagnostics temporary }
