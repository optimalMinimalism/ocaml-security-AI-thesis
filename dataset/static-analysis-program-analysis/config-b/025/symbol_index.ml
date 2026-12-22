module M = Map.Make (String)
module S = Set.Make (String)

type declaration_id = string
type reference_id = string
type scope_id = string

type scope = { scope_id : scope_id; parent : scope_id option }
type declaration = {
  declaration_id : declaration_id;
  name : string;
  scope : scope_id;
}
type reference = {
  reference_id : reference_id;
  name : string;
  scope : scope_id;
}
type import = { source_module : string; source_name : string; alias : string }
type export =
  | Local of { declaration_id : declaration_id; public_name : string }
  | Reexport of {
      source_module : string;
      source_name : string;
      public_name : string;
    }
type module_tree = {
  module_name : string;
  scopes : scope list;
  declarations : declaration list;
  references : reference list;
  imports : import list;
  exports : export list;
}
type resolution = Resolved of declaration_id | Missing | Ambiguous of declaration_id list

type diagnostic_site =
  | Import_site of int
  | Reexport_site of int
  | Reference_site of reference_id

type diagnostic_reason =
  | Missing_module of string
  | Empty_export of string * string
  | Unresolved_reference
  | Ambiguous_reference of declaration_id list

type diagnostic = {
  module_name : string;
  site : diagnostic_site;
  reason : diagnostic_reason;
}
type reference_change = {
  reference_id : reference_id;
  before : resolution option;
  after : resolution option;
}
type export_change = {
  module_name : string;
  public_name : string;
  before : declaration_id list option;
  after : declaration_id list option;
}
type changes = {
  reference_changes : reference_change list;
  export_changes : export_change list;
}
type update = Add of module_tree | Replace of module_tree | Remove of string

type export_table_internal = S.t M.t

type cache = {
  exported : export_table_internal;
  resolved : resolution M.t;
  problems : diagnostic list;
}

type t = {
  modules : module_tree M.t;
  caches : cache M.t;
  references : resolution M.t;
  uses : S.t M.t;
}
type update_result = {
  index : t;
  recomputed_modules : string list;
  changes : changes;
}
type edit_target = Declaration of declaration_id | Reference of reference_id
type text_edit = {
  module_name : string;
  target : edit_target;
  old_name : string;
  new_name : string;
}
type rename_preview = {
  edits : text_edit list;
  changes : changes;
  diagnostics : diagnostic list;
}

let set_at key map = match M.find_opt key map with None -> S.empty | Some s -> s
let add_candidates key candidates map =
  M.add key (S.union candidates (set_at key map)) map

let export_name = function
  | Local e -> e.public_name
  | Reexport e -> e.public_name

let empty_exports (tree : module_tree) =
  List.fold_left (fun m e -> M.add (export_name e) S.empty m) M.empty tree.exports

let source_candidates tables source name =
  match M.find_opt source tables with
  | None -> S.empty
  | Some table -> set_at name table

let evaluate_exports tables (tree : module_tree) =
  List.fold_left
    (fun table -> function
      | Local e -> add_candidates e.public_name (S.singleton e.declaration_id) table
      | Reexport e ->
          add_candidates e.public_name
            (source_candidates tables e.source_module e.source_name) table)
    (empty_exports tree) tree.exports

let classify candidates =
  match S.elements candidates with
  | [] -> Missing
  | [id] -> Resolved id
  | ids -> Ambiguous ids

let compile_cache modules tables (tree : module_tree) =
  let parents = List.fold_left
      (fun m (s : scope) -> M.add s.scope_id s.parent m) M.empty tree.scopes in
  let locals = List.fold_left
      (fun scopes (d : declaration) ->
        let names = match M.find_opt d.scope scopes with
          | None -> M.empty | Some names -> names in
        M.add d.scope (add_candidates d.name (S.singleton d.declaration_id) names) scopes)
      M.empty tree.declarations in
  let imported = List.fold_left
      (fun names (i : import) ->
        add_candidates i.alias
          (source_candidates tables i.source_module i.source_name) names)
      M.empty tree.imports in
  let rec lookup scope name =
    let candidates = match M.find_opt scope locals with
      | None -> S.empty | Some names -> set_at name names in
    if not (S.is_empty candidates) then candidates
    else match M.find scope parents with
      | Some parent -> lookup parent name
      | None -> set_at name imported in
  let resolved = List.fold_left
      (fun m (r : reference) -> M.add r.reference_id (classify (lookup r.scope r.name)) m)
      M.empty tree.references in
  let problems = ref [] in
  let report site reason =
    problems := { module_name = tree.module_name; site; reason } :: !problems in
  let check_source site source name =
    if not (M.mem source modules) then report site (Missing_module source)
    else if S.is_empty (source_candidates tables source name) then
      report site (Empty_export (source, name)) in
  List.iteri (fun n (i : import) ->
      check_source (Import_site n) i.source_module i.source_name) tree.imports;
  List.iteri (fun n -> function
      | Local _ -> ()
      | Reexport e -> check_source (Reexport_site n) e.source_module e.source_name)
    tree.exports;
  M.iter (fun id -> function
      | Resolved _ -> ()
      | Missing -> report (Reference_site id) Unresolved_reference
      | Ambiguous ids -> report (Reference_site id) (Ambiguous_reference ids)) resolved;
  { exported = M.find tree.module_name tables;
    resolved; problems = List.sort_uniq compare !problems }

let assemble modules caches =
  let references = M.fold
      (fun _ cache all -> M.fold M.add cache.resolved all) caches M.empty in
  let uses = M.fold (fun reference_id state uses -> match state with
      | Resolved id -> add_candidates id (S.singleton reference_id) uses
      | Missing | Ambiguous _ -> uses) references M.empty in
  { modules; caches; references; uses }

(* Tables outside the region are boundary conditions. Inside the region every
   name starts empty, including after deletions: no stale cyclic support remains.
   Each pass only adds candidates from the finite set of declaration IDs. *)
let recompute modules previous_caches region =
  let preserved = M.filter
      (fun name _ -> M.mem name modules && not (S.mem name region)) previous_caches in
  let tables = M.map (fun cache -> cache.exported) preserved in
  let tables = S.fold (fun name tables ->
      match M.find_opt name modules with
      | None -> tables
      | Some tree -> M.add name (empty_exports tree) tables) region tables in
  let current = ref tables in
  let changed = ref true in
  while !changed do
    let previous = !current in
    let next = S.fold (fun name tables ->
        match M.find_opt name modules with
        | None -> tables
        | Some tree -> M.add name (evaluate_exports previous tree) tables)
        region previous in
    changed := not (M.equal (M.equal S.equal) previous next);
    current := next
  done;
  let caches = S.fold (fun name caches ->
      match M.find_opt name modules with
      | None -> caches
      | Some tree -> M.add name (compile_cache modules !current tree) caches)
      region preserved in
  assemble modules caches

let build (trees : module_tree list) : t =
  let modules = List.fold_left (fun modules (tree : module_tree) ->
      if M.mem tree.module_name modules then invalid_arg "Symbol_index.build: duplicate module";
      M.add tree.module_name tree modules) M.empty trees in
  let region = M.fold (fun name _ set -> S.add name set) modules S.empty in
  recompute modules M.empty region

let resolve_reference (index : t) (id : reference_id) : resolution option =
  M.find_opt id index.references

let find_uses (index : t) (id : declaration_id) : reference_id list =
  S.elements (set_at id index.uses)

let export_table (index : t) (name : string) : (string * declaration_id list) list option =
  match M.find_opt name index.caches with
  | None -> None
  | Some cache -> Some (List.map (fun (n, ids) -> n, S.elements ids) (M.bindings cache.exported))

let diagnostics (index : t) : diagnostic list =
  M.fold (fun _ cache all -> List.rev_append cache.problems all) index.caches []
  |> List.sort_uniq compare

let keys_union a b =
  let add map set = M.fold (fun key _ set -> S.add key set) map set in
  add b (add a S.empty)

let differences (old_index : t) (new_index : t) : changes =
  let reference_changes = S.elements (keys_union old_index.references new_index.references)
    |> List.filter_map (fun reference_id ->
        let before = M.find_opt reference_id old_index.references in
        let after = M.find_opt reference_id new_index.references in
        if before = after then None
        else Some ({ reference_id; before; after } : reference_change)) in
  let export_changes = S.elements (keys_union old_index.caches new_index.caches)
    |> List.concat_map (fun module_name ->
        let table index = match M.find_opt module_name index.caches with
          | None -> M.empty | Some cache -> cache.exported in
        let old_table = table old_index and new_table = table new_index in
        S.elements (keys_union old_table new_table)
        |> List.filter_map (fun public_name ->
            let get table = Option.map S.elements (M.find_opt public_name table) in
            let before = get old_table and after = get new_table in
            if before = after then None
            else Some ({ module_name; public_name; before; after } : export_change))) in
  { reference_changes; export_changes }

let dependencies (tree : module_tree) =
  let names = List.fold_left
      (fun names (i : import) -> S.add i.source_module names) S.empty tree.imports in
  List.fold_left (fun names -> function
      | Local _ -> names
      | Reexport e -> S.add e.source_module names) names tree.exports

let affected old_modules new_modules changed =
  (* Edges are kept even when their source module does not exist. *)
  let add_reverse modules reverse = M.fold (fun name tree reverse ->
      S.fold (fun source reverse ->
          add_candidates source (S.singleton name) reverse)
        (dependencies tree) reverse) modules reverse in
  let reverse = add_reverse new_modules (add_reverse old_modules M.empty) in
  let rec walk pending visited =
    if S.is_empty pending then visited
    else
      let name = S.min_elt pending in
      let pending = S.remove name pending in
      let unseen = S.diff (set_at name reverse) visited in
      walk (S.union pending unseen) (S.union visited unseen) in
  walk (S.singleton changed) (S.singleton changed)

let update (index : t) (operation : update) : update_result =
  let changed, modules = match operation with
    | Add tree ->
        if M.mem tree.module_name index.modules then
          invalid_arg "Symbol_index.update: Add requires an absent module";
        tree.module_name, M.add tree.module_name tree index.modules
    | Replace tree ->
        if not (M.mem tree.module_name index.modules) then
          invalid_arg "Symbol_index.update: Replace requires an existing module";
        tree.module_name, M.add tree.module_name tree index.modules
    | Remove name ->
        if not (M.mem name index.modules) then
          invalid_arg "Symbol_index.update: Remove requires an existing module";
        name, M.remove name index.modules in
  let region = affected index.modules modules changed in
  let next = recompute modules index.caches region in
  { index = next; recomputed_modules = S.elements region;
    changes = differences index next }

let preview_rename (index : t) (id : declaration_id) (new_name : string) : rename_preview =
  let found = ref false in
  let edits = ref [] in
  let add_edit module_name target old_name =
    if old_name <> new_name then
      edits := { module_name; target; old_name; new_name } :: !edits in
  let trees = M.bindings index.modules |> List.map (fun (_, tree) ->
      let declarations = List.map (fun (d : declaration) ->
          if d.declaration_id = id then begin
            found := true;
            add_edit tree.module_name (Declaration id) d.name;
            { d with name = new_name }
          end else d) tree.declarations in
      let references = List.map (fun (r : reference) ->
          match resolve_reference index r.reference_id with
          | Some (Resolved target) when target = id ->
              add_edit tree.module_name (Reference r.reference_id) r.name;
              { r with name = new_name }
          | _ -> r) tree.references in
      { tree with declarations; references }) in
  if not !found then invalid_arg "Symbol_index.preview_rename: unknown declaration";
  let temporary = build trees in
  { edits = List.sort_uniq compare !edits;
    changes = differences index temporary;
    diagnostics = diagnostics temporary }
