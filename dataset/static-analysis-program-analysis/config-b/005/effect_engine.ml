module S = Set.Make (String)
module M = Map.Make (String)

let invalid message = invalid_arg ("Effect_engine: " ^ message)
let field name json = Yojson.Basic.Util.member name json
let string json = Yojson.Basic.Util.to_string json
let list json = Yojson.Basic.Util.to_list json
let text name json = string (field name json)
let items name json = list (field name json)
let resource_set json =
  List.fold_left (fun acc value -> S.add (string value) acc) S.empty (list json)

let find name map =
  match M.find_opt name map with
  | Some value -> value
  | None -> invalid ("nome sconosciuto: " ^ name)

let add_unique name value map =
  if M.mem name map then invalid ("nome duplicato: " ^ name);
  M.add name value map

type summary = { reads : S.t; writes : S.t }
type op = Read of string | Write of string | Call of string
type block = { succ : string list; ops : op list }
type body = { entry : string; blocks : block M.t }
type facts = { direct : summary; calls : S.t }
type update = { id : string; replacements : body M.t }
type query = { left : string; right : string }
type state = {
  mutable bodies : body M.t;
  mutable facts : facts M.t;
  mutable callers : S.t M.t;
  mutable summaries : summary M.t;
  externals : summary M.t;
}

let empty = { reads = S.empty; writes = S.empty }
let union a b =
  { reads = S.union a.reads b.reads; writes = S.union a.writes b.writes }
let equal a b = S.equal a.reads b.reads && S.equal a.writes b.writes

let parse_op json =
  match text "kind" json with
  | "read" -> Read (text "resource" json)
  | "write" -> Write (text "resource" json)
  | "call" -> Call (text "callee" json)
  | kind -> invalid ("operazione sconosciuta: " ^ kind)

let parse_body json =
  let blocks =
    List.fold_left
      (fun acc block ->
        let id = text "id" block in
        let value = {
          succ = List.map string (items "succ" block);
          ops = List.map parse_op (items "ops" block);
        } in
        add_unique id value acc)
      M.empty (items "blocks" json)
  in
  let entry = text "entry" json in
  if not (M.mem entry blocks) then invalid ("ingresso inesistente: " ^ entry);
  M.iter (fun _ block ->
    List.iter (fun id ->
      if not (M.mem id blocks) then invalid ("successore inesistente: " ^ id))
      block.succ) blocks;
  { entry; blocks }

let parse_bodies jsons =
  List.fold_left (fun acc json ->
    add_unique (text "name" json) (parse_body json) acc) M.empty jsons

let extract body =
  let rec visit pending visited direct calls =
    match pending with
    | [] -> { direct; calls }
    | id :: rest when S.mem id visited -> visit rest visited direct calls
    | id :: rest ->
        let block = find id body.blocks in
        let direct, calls = List.fold_left
          (fun (effects, calls) op ->
            match op with
            | Read resource ->
                { effects with reads = S.add resource effects.reads }, calls
            | Write resource ->
                { effects with writes = S.add resource effects.writes }, calls
            | Call callee -> effects, S.add callee calls)
          (direct, calls) block.ops
        in
        visit (List.rev_append block.succ rest) (S.add id visited) direct calls
  in
  visit [body.entry] S.empty empty S.empty

(* L'indice diretto è facts.calls; questo è l'indice inverso, inclusi gli esterni. *)
let index_callers facts =
  M.fold (fun caller info index ->
    S.fold (fun callee index ->
      let previous = match M.find_opt callee index with
        | None -> S.empty | Some names -> names
      in
      M.add callee (S.add caller previous) index)
      info.calls index) facts M.empty

let union_indices before after =
  M.union (fun _ a b -> Some (S.union a b)) before after

let caller_closure index seeds =
  let rec loop pending visited =
    if S.is_empty pending then visited
    else
      let name = S.min_elt pending in
      let pending = S.remove name pending in
      let parents = match M.find_opt name index with
        | None -> S.empty | Some names -> names
      in
      let fresh = S.diff parents visited in
      loop (S.union pending fresh) (S.union visited fresh)
  in
  loop seeds seeds

let names map = M.fold (fun name _ acc -> S.add name acc) map S.empty

let validate_calls bodies externals =
  M.iter (fun _ body ->
    M.iter (fun _ block ->
      List.iter (function
        | Call name when not (M.mem name bodies || M.mem name externals) ->
            invalid ("destinazione inesistente: " ^ name)
        | _ -> ()) block.ops) body.blocks) bodies

(* Iterazione sincrona: i valori al di fuori di affected restano immutati.
   Il reset elimina anche gli effetti sostenuti solo da vecchi cicli. *)
let solve state affected =
  let current = ref (S.fold (fun name acc -> M.add name empty acc)
    affected state.summaries) in
  let stable = ref false in
  while not !stable do
    let previous = !current in
    stable := true;
    let next = S.fold (fun name acc ->
      let info = find name state.facts in
      let value = S.fold (fun callee effects ->
        let callee_summary = match M.find_opt callee previous with
          | Some value -> value
          | None -> find callee state.externals
        in
        union effects callee_summary) info.calls info.direct
      in
      if not (equal value (find name previous)) then stable := false;
      M.add name value acc) affected previous
    in
    current := next
  done;
  state.summaries <- !current

let json_set values = `List (List.map (fun value -> `String value) (S.elements values))
let json_summary summary =
  `Assoc ["reads", json_set summary.reads; "writes", json_set summary.writes]

let conflict summaries query =
  let a = find query.left summaries and b = find query.right summaries in
  let resources = S.union (S.inter a.writes b.reads)
    (S.union (S.inter a.reads b.writes) (S.inter a.writes b.writes)) in
  `Assoc ["left", `String query.left; "right", `String query.right;
          "resources", json_set resources]

let phase state queries id recalculated previous =
  let changed = M.fold (fun name summary acc ->
    if equal summary (find name previous) then acc else S.add name acc)
    state.summaries S.empty
  in
  `Assoc [
    "id", `String id;
    "summaries", `Assoc (List.map (fun (name, value) -> name, json_summary value)
      (M.bindings state.summaries));
    "recalculated", json_set recalculated;
    "changed", json_set changed;
    "conflicts", `List (List.map (conflict state.summaries) queries);
  ]

let apply_update state update =
  (* Preparazione completa prima di pubblicare i nuovi corpi e indici. *)
  M.iter (fun name _ ->
    if not (M.mem name state.bodies) then invalid ("sostituzione sconosciuta: " ^ name))
    update.replacements;
  let bodies = M.fold M.add update.replacements state.bodies in
  validate_calls bodies state.externals;
  let facts = M.fold (fun name body acc -> M.add name (extract body) acc)
    update.replacements state.facts in
  let callers = index_callers facts in
  let affected = caller_closure (union_indices state.callers callers)
    (names update.replacements) in
  state.bodies <- bodies;
  state.facts <- facts;
  state.callers <- callers;
  solve state affected;
  affected

let run document =
  let bodies = parse_bodies (items "functions" document) in
  let externals = List.fold_left (fun acc json ->
    let name = text "name" json in
    if M.mem name bodies then invalid ("simbolo interno ed esterno: " ^ name);
    add_unique name {
      reads = resource_set (field "reads" json);
      writes = resource_set (field "writes" json);
    } acc) M.empty (items "externals" document) in
  validate_calls bodies externals;
  let updates = List.map (fun json -> {
    id = text "id" json;
    replacements = parse_bodies (items "replacements" json);
  }) (items "updates" document) in
  let queries = List.map (fun json ->
    let left = text "left" json and right = text "right" json in
    if not (M.mem left bodies && M.mem right bodies) then
      invalid "le interrogazioni richiedono funzioni definite";
    { left; right }) (items "queries" document) in
  let facts = M.map extract bodies in
  let state = {
    bodies; facts; callers = index_callers facts;
    summaries = M.map (fun _ -> empty) bodies; externals;
  } in
  let previous = state.summaries in
  let all = names bodies in
  solve state all;
  let initial = phase state queries "initial" all previous in
  let rec execute acc = function
    | [] -> List.rev acc
    | update :: rest ->
        let previous = state.summaries in
        let affected = apply_update state update in
        let result = phase state queries update.id affected previous in
        execute (result :: acc) rest
  in
  `Assoc ["phases", `List (execute [initial] updates)]
