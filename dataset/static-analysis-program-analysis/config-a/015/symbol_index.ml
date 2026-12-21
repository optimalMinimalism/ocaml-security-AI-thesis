module S = Set.Make (String)
module M = Map.Make (String)

type scope = { scope_id : string; parent : string option }
type declaration = { declaration_id : string; name : string; scope : string }
type reference = { reference_id : string; name : string; scope : string }
type import = { source : string; exported_name : string; alias : string }
type export = Local of string * string | Reexport of string * string * string
type modul = { module_name : string; scopes : scope list; declarations : declaration list; references : reference list; imports : import list; exports : export list }
type resolution = Missing | Resolved of string | Ambiguous of string list
type diagnostic = Import_missing of string * import | Reexport_missing of string * export
type reference_change = { reference_id : string; before : resolution option; after : resolution option }
type export_change = { module_name : string; public_name : string; before_ids : string list; after_ids : string list }
type update_result = { recalculated : string list; reference_changes : reference_change list; export_changes : export_change list }
type update = Add of modul | Replace of modul | Remove of string
type text_change = Declaration_text of string * string * string | Reference_text of string * string * string
type rename_preview = { text_changes : text_change list; resolution_changes : reference_change list }
type table = S.t M.t
type t = { modules : modul M.t; tables : table M.t; resolutions : resolution M.t; uses : S.t M.t; problems : diagnostic list }

let get key map = match M.find_opt key map with Some x -> x | None -> S.empty
let table name tables = match M.find_opt name tables with Some x -> x | None -> M.empty
let add_set key values map = if S.is_empty values then map else M.add key (S.union values (get key map)) map
let dependencies m =
  let s = List.fold_left (fun s (i : import) -> S.add i.source s) S.empty m.imports in
  List.fold_left (fun s -> function Local _ -> s | Reexport (src, _, _) -> S.add src s) s m.exports
let classify s = match S.elements s with [] -> Missing | [id] -> Resolved id | ids -> Ambiguous ids
let local_table m =
  let ids = List.fold_left (fun s (d : declaration) -> S.add d.declaration_id s) S.empty m.declarations in
  List.fold_left (fun t -> function
    | Local (id, public_name) when S.mem id ids -> add_set public_name (S.singleton id) t
    | _ -> t) M.empty m.exports
let calculate_tables modules old affected =
  let initial = S.fold (fun name tables ->
    match M.find_opt name modules with None -> M.remove name tables | Some m -> M.add name (local_table m) tables) affected old in
  let rec fixed tables =
    let next = S.fold (fun name acc -> match M.find_opt name modules with
      | None -> acc
      | Some m ->
        let t = List.fold_left (fun t -> function
          | Local _ -> t
          | Reexport (src, source_name, dest) -> add_set dest (get source_name (table src tables)) t) (table name tables) m.exports in
        M.add name t acc) affected tables in
    if M.equal (M.equal S.equal) tables next then next else fixed next
  in fixed initial
let resolve m tables (r : reference) =
  let parents = List.fold_left (fun acc (s : scope) -> M.add s.scope_id s.parent acc) M.empty m.scopes in
  let rec lexical scope =
    let found = List.fold_left (fun ids (d : declaration) ->
      if d.scope = scope && d.name = r.name then S.add d.declaration_id ids else ids) S.empty m.declarations in
    if not (S.is_empty found) then found else
    match M.find_opt scope parents with Some (Some p) -> lexical p | _ ->
      List.fold_left (fun ids (i : import) ->
        if i.alias = r.name then S.union ids (get i.exported_name (table i.source tables)) else ids) S.empty m.imports
  in classify (lexical r.scope)
let assemble modules tables =
  let resolutions = M.fold (fun _ m acc -> List.fold_left (fun acc (r : reference) -> M.add r.reference_id (resolve m tables r) acc) acc m.references) modules M.empty in
  let uses = M.fold (fun ref_id result acc -> match result with Resolved id -> add_set id (S.singleton ref_id) acc | _ -> acc) resolutions M.empty in
  let problems = M.fold (fun name m acc ->
    let acc = List.fold_left (fun acc (i : import) -> if S.is_empty (get i.exported_name (table i.source tables)) then Import_missing (name, i) :: acc else acc) acc m.imports in
    List.fold_left (fun acc e -> match e with
      | Reexport (src, source_name, _) when S.is_empty (get source_name (table src tables)) -> Reexport_missing (name, e) :: acc
      | _ -> acc) acc m.exports) modules [] |> List.sort compare in
  { modules; tables; resolutions; uses; problems }
let build ms =
  let modules = List.fold_left (fun acc m -> if M.mem m.module_name acc then invalid_arg "duplicate module" else M.add m.module_name m acc) M.empty ms in
  let affected = M.fold (fun name _ s -> S.add name s) modules S.empty in
  assemble modules (calculate_tables modules M.empty affected)
let resolve_reference t id = M.find_opt id t.resolutions
let find_uses t id = S.elements (get id t.uses)
let exports t name = M.bindings (table name t.tables) |> List.map (fun (n, ids) -> n, S.elements ids)
let diagnostics t = t.problems
let reference_diff a b =
  let keys = M.fold (fun k _ s -> S.add k s) a.resolutions S.empty |> fun s -> M.fold (fun k _ s -> S.add k s) b.resolutions s in
  S.elements keys |> List.filter_map (fun reference_id ->
    let before = M.find_opt reference_id a.resolutions and after = M.find_opt reference_id b.resolutions in
    if before = after then None else Some { reference_id; before; after })
let export_diff a b =
  let names = M.fold (fun k _ s -> S.add k s) a.tables S.empty |> fun s -> M.fold (fun k _ s -> S.add k s) b.tables s in
  S.elements names |> List.concat_map (fun module_name ->
    let x = table module_name a.tables and y = table module_name b.tables in
    let keys = M.fold (fun k _ s -> S.add k s) x S.empty |> fun s -> M.fold (fun k _ s -> S.add k s) y s in
    S.elements keys |> List.filter_map (fun public_name ->
      let before_ids = S.elements (get public_name x) and after_ids = S.elements (get public_name y) in
      if before_ids = after_ids then None else Some { module_name; public_name; before_ids; after_ids }))
let update t change =
  let name, modules = match change with
    | Add m -> if M.mem m.module_name t.modules then invalid_arg "module already exists"; m.module_name, M.add m.module_name m t.modules
    | Replace m -> if not (M.mem m.module_name t.modules) then invalid_arg "module does not exist"; m.module_name, M.add m.module_name m t.modules
    | Remove n -> if not (M.mem n t.modules) then invalid_arg "module does not exist"; n, M.remove n t.modules in
  let rec closure affected =
    let extend modules affected = M.fold (fun n m s -> if not (S.is_empty (S.inter (dependencies m) affected)) then S.add n s else s) modules affected in
    let next = extend modules (extend t.modules affected) in
    if S.equal affected next then next else closure next in
  let affected = closure (S.singleton name) in
  let next = assemble modules (calculate_tables modules t.tables affected) in
  next, { recalculated = S.elements affected; reference_changes = reference_diff t next; export_changes = export_diff t next }
let preview_rename t id new_name =
  let found = M.fold (fun _ m acc -> match acc with Some _ -> acc | None -> List.find_opt (fun (d : declaration) -> d.declaration_id = id) m.declarations) t.modules None in
  match found with None -> None | Some declaration ->
    let uses = get id t.uses in
    let changes = ref [] in
    if declaration.name <> new_name then changes := Declaration_text (id, declaration.name, new_name) :: !changes;
    let modules = M.map (fun m ->
      let declarations = List.map (fun (d : declaration) -> if d.declaration_id = id then { d with name = new_name } else d) m.declarations in
      let references = List.map (fun (r : reference) -> if S.mem r.reference_id uses then (if r.name <> new_name then changes := Reference_text (r.reference_id, r.name, new_name) :: !changes; { r with name = new_name }) else r) m.references in
      { m with declarations; references }) t.modules in
    let temp = build (List.map snd (M.bindings modules)) in
    Some { text_changes = List.sort compare !changes; resolution_changes = reference_diff t temp }
