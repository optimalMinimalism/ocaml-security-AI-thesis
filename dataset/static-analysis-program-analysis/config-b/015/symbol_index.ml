module S = Set.Make (String)
module M = Map.Make (String)
module Pair = struct type t = string * string let compare = compare end
module PM = Map.Make (Pair)

type scope = { id : string; parent : string option }
type declaration = { id : string; name : string; scope : string }
type reference = { id : string; name : string; scope : string }
type import = { source : string; source_name : string; alias : string }
type export =
  | Local of { declaration_id : string; public_name : string }
  | Reexport of { source : string; source_name : string; public_name : string }
type module_ = {
  name : string; scopes : scope list; declarations : declaration list;
  references : reference list; imports : import list; exports : export list;
}
type resolution = Missing | Resolved of string | Ambiguous of string list
type diagnostic =
  | Missing_import of { module_name : string; source : string; source_name : string; alias : string }
  | Missing_reexport of { module_name : string; source : string; source_name : string; public_name : string }
type reference_change = { reference_id : string; before : resolution option; after : resolution option }
type export_change = { module_name : string; public_name : string; before_ids : string list option; after_ids : string list option }
type update = Add of module_ | Replace of module_ | Remove of string
type update_result = { recalculated : string list; reference_changes : reference_change list; export_changes : export_change list }
type text_change = Declaration_text of string * string * string | Reference_text of string * string * string
type rename_preview = { text_changes : text_change list; reference_changes : reference_change list }
type table = S.t M.t
type t = {
  modules : module_ M.t;
  tables : table M.t;
  resolutions : resolution M.t;
  uses : S.t M.t;
  diagnostics_ : diagnostic list;
}

let get_set key map = match M.find_opt key map with Some x -> x | None -> S.empty
let get_table key map = match M.find_opt key map with Some x -> x | None -> M.empty
let export_set tables modul name = get_set name (get_table modul tables)
let add_set key values map = M.add key (S.union values (get_set key map)) map
let resolution s = match S.elements s with [] -> Missing | [x] -> Resolved x | xs -> Ambiguous xs
let public_name = function Local x -> x.public_name | Reexport x -> x.public_name
let empty_table m = List.fold_left (fun t e -> M.add (public_name e) S.empty t) M.empty m.exports

(* Starting affected tables at bottom is essential for deletions in cycles. *)
let compute_tables modules old_tables affected =
  let tables = M.fold (fun name m acc ->
    if S.mem name affected then M.add name (empty_table m) acc
    else M.add name (get_table name old_tables) acc) modules M.empty in
  let rec iterate tables =
    let next = M.fold (fun name m acc ->
      if not (S.mem name affected) then acc else
      let table = List.fold_left (fun table e -> match e with
        | Local x -> add_set x.public_name (S.singleton x.declaration_id) table
        | Reexport x -> add_set x.public_name (export_set tables x.source x.source_name) table)
        (empty_table m) m.exports in
      M.add name table acc) modules tables in
    if M.equal (M.equal S.equal) tables next then next else iterate next
  in iterate tables

let resolve_in_module tables m =
  let parents = List.fold_left (fun acc (s : scope) -> M.add s.id s.parent acc) M.empty m.scopes in
  let local = List.fold_left (fun acc (d : declaration) ->
    let key = (d.scope, d.name) in
    let prev = match PM.find_opt key acc with Some s -> s | None -> S.empty in
    PM.add key (S.add d.id prev) acc) PM.empty m.declarations in
  let imports = List.fold_left (fun acc (i : import) ->
    add_set i.alias (export_set tables i.source i.source_name) acc) M.empty m.imports in
  let rec lookup scope name =
    match PM.find_opt (scope, name) local with
    | Some ids when not (S.is_empty ids) -> ids
    | _ -> (match M.find scope parents with Some p -> lookup p name | None -> get_set name imports)
  in
  List.fold_left (fun acc (r : reference) -> M.add r.id (resolution (lookup r.scope r.name)) acc) M.empty m.references

let module_diagnostics tables m =
  let imports = List.filter_map (fun (i : import) ->
    if S.is_empty (export_set tables i.source i.source_name) then
      Some (Missing_import { module_name = m.name; source = i.source; source_name = i.source_name; alias = i.alias })
    else None) m.imports in
  let exports = List.filter_map (function
    | Local _ -> None
    | Reexport x -> if S.is_empty (export_set tables x.source x.source_name) then
        Some (Missing_reexport { module_name = m.name; source = x.source; source_name = x.source_name; public_name = x.public_name })
      else None) m.exports in
  imports @ exports

let assemble modules tables resolutions =
  let uses = M.fold (fun rid r acc -> match r with
    | Resolved id -> add_set id (S.singleton rid) acc
    | Missing | Ambiguous _ -> acc) resolutions M.empty in
  let diagnostics_ = M.fold (fun _ m acc -> module_diagnostics tables m @ acc) modules [] |> List.sort compare in
  { modules; tables; resolutions; uses; diagnostics_ }

let module_map modules =
  List.fold_left (fun acc m ->
    if M.mem m.name acc then invalid_arg ("duplicate module: " ^ m.name);
    M.add m.name m acc) M.empty modules
let all_names modules = M.fold (fun k _ s -> S.add k s) modules S.empty
let build ms =
  let modules = module_map ms in
  let tables = compute_tables modules M.empty (all_names modules) in
  let resolutions = M.fold (fun _ m acc -> M.union (fun _ _ b -> Some b) acc (resolve_in_module tables m)) modules M.empty in
  assemble modules tables resolutions
let resolve_reference t id = M.find_opt id t.resolutions
let find_uses t id = S.elements (get_set id t.uses)
let exports t name = Option.map (fun table -> M.bindings table |> List.map (fun (n, ids) -> n, S.elements ids)) (M.find_opt name t.tables)
let diagnostics t = t.diagnostics_

let dependencies m =
  let s = List.fold_left (fun s (i : import) -> S.add i.source s) S.empty m.imports in
  List.fold_left (fun s -> function Local _ -> s | Reexport x -> S.add x.source s) s m.exports
let reverse_dependencies modules =
  M.fold (fun name m acc -> S.fold (fun dep acc -> add_set dep (S.singleton name) acc) (dependencies m) acc) modules M.empty
let affected old_modules new_modules changed =
  let a = reverse_dependencies old_modules and b = reverse_dependencies new_modules in
  let rec walk seen = function
    | [] -> seen
    | x :: rest ->
      let dependents = S.union (get_set x a) (get_set x b) in
      let fresh = S.diff dependents seen in
      walk (S.union seen fresh) (S.elements fresh @ rest)
  in walk (S.singleton changed) [changed]

let reference_diff old_ new_ =
  let keys = M.fold (fun k _ s -> S.add k s) old_ S.empty |> fun s -> M.fold (fun k _ s -> S.add k s) new_ s in
  S.elements keys |> List.filter_map (fun reference_id ->
    let before = M.find_opt reference_id old_ and after = M.find_opt reference_id new_ in
    if before = after then None else Some { reference_id; before; after })
let flatten_tables tables =
  M.fold (fun modul table acc -> M.fold (fun name ids acc -> PM.add (modul, name) (S.elements ids) acc) table acc) tables PM.empty
let export_diff old_ new_ =
  let a = flatten_tables old_ and b = flatten_tables new_ in
  let keys = PM.fold (fun k _ s -> k :: s) a [] @ PM.fold (fun k _ s -> k :: s) b [] |> List.sort_uniq compare in
  List.filter_map (fun (module_name, public_name) ->
    let before_ids = PM.find_opt (module_name, public_name) a and after_ids = PM.find_opt (module_name, public_name) b in
    if before_ids = after_ids then None else Some { module_name; public_name; before_ids; after_ids }) keys

let update t operation =
  let changed, modules = match operation with
    | Add m -> if M.mem m.name t.modules then invalid_arg "Add: module already exists"; m.name, M.add m.name m t.modules
    | Replace m -> if not (M.mem m.name t.modules) then invalid_arg "Replace: module does not exist"; m.name, M.add m.name m t.modules
    | Remove name -> if not (M.mem name t.modules) then invalid_arg "Remove: module does not exist"; name, M.remove name t.modules in
  let region = affected t.modules modules changed in
  let tables = compute_tables modules t.tables region in
  let resolutions = M.fold (fun name m acc ->
    if S.mem name region then M.union (fun _ _ b -> Some b) acc (resolve_in_module tables m)
    else List.fold_left (fun acc (r : reference) ->
      match M.find_opt r.id t.resolutions with Some v -> M.add r.id v acc | None -> acc) acc m.references) modules M.empty in
  let next = assemble modules tables resolutions in
  let result = { recalculated = S.elements region;
    reference_changes = reference_diff t.resolutions next.resolutions;
    export_changes = export_diff t.tables next.tables } in
  next, result

let preview_rename t declaration_id new_name =
  let found = M.fold (fun _ m acc -> match acc with Some _ -> acc | None ->
    List.find_opt (fun (d : declaration) -> d.id = declaration_id) m.declarations) t.modules None in
  let declaration = match found with Some d -> d | None -> invalid_arg "preview_rename: unknown declaration" in
  let used = get_set declaration_id t.uses in
  let text_changes = ref [] in
  if declaration.name <> new_name then text_changes := [Declaration_text (declaration_id, declaration.name, new_name)];
  let modules = M.map (fun m ->
    let declarations = List.map (fun (d : declaration) -> if d.id = declaration_id then { d with name = new_name } else d) m.declarations in
    let references = List.map (fun (r : reference) ->
      if S.mem r.id used then (
        if r.name <> new_name then text_changes := Reference_text (r.id, r.name, new_name) :: !text_changes;
        { r with name = new_name }) else r) m.references in
    { m with declarations; references }) t.modules in
  let temporary = build (List.map snd (M.bindings modules)) in
  { text_changes = List.sort compare !text_changes; reference_changes = reference_diff t.resolutions temporary.resolutions }
