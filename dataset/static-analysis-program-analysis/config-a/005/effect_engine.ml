module S = Set.Make (String)
module M = Map.Make (String)
module J = Yojson.Basic.Util

type summary = { reads : S.t; writes : S.t }
type fact = { direct : summary; calls : S.t }
type state = {
  mutable facts : fact M.t;
  mutable callers : S.t M.t;
  mutable summaries : summary M.t;
  externals : summary M.t;
}

let empty = { reads = S.empty; writes = S.empty }
let union a b =
  { reads = S.union a.reads b.reads; writes = S.union a.writes b.writes }
let equal a b = S.equal a.reads b.reads && S.equal a.writes b.writes
let field = J.member
let string_field key json = J.to_string (field key json)
let list_field key json = J.to_list (field key json)
let resources json =
  List.fold_left (fun set item -> S.add (J.to_string item) set)
    S.empty (J.to_list json)

(* Il cammino nel CFG parte solo dall'ingresso. Ogni blocco viene visitato
   una volta, anche in presenza di cicli. *)
let extract definition =
  let blocks =
    List.fold_left
      (fun map block -> M.add (string_field "id" block) block map)
      M.empty (list_field "blocks" definition)
  in
  let rec visit seen pending direct calls =
    match pending with
    | [] -> { direct; calls }
    | id :: rest when S.mem id seen -> visit seen rest direct calls
    | id :: rest ->
        let block = M.find id blocks in
        let direct, calls =
          List.fold_left
            (fun (effects, targets) op ->
              match string_field "kind" op with
              | "read" ->
                  ({ effects with reads =
                       S.add (string_field "resource" op) effects.reads }, targets)
              | "write" ->
                  ({ effects with writes =
                       S.add (string_field "resource" op) effects.writes }, targets)
              | "call" ->
                  (effects, S.add (string_field "callee" op) targets)
              | kind -> invalid_arg ("Operazione sconosciuta: " ^ kind))
            (direct, calls) (list_field "ops" block)
        in
        let successors = List.map J.to_string (list_field "succ" block) in
        visit (S.add id seen) (List.rev_append successors rest) direct calls
  in
  visit S.empty [string_field "entry" definition] empty S.empty

(* L'indice inverso riguarda solo le funzioni definite. Le chiamate agli
   esterni restano nell'indice diretto, ma non propagano invalidazioni. *)
let reverse_calls facts =
  let base = M.map (fun _ -> S.empty) facts in
  M.fold
    (fun caller fact index ->
      S.fold
        (fun callee index ->
          match M.find_opt callee index with
          | None -> index
          | Some callers -> M.add callee (S.add caller callers) index)
        fact.calls index)
    facts base

let merge_callers old_index new_index =
  M.merge
    (fun _ old_value new_value ->
      match old_value, new_value with
      | None, None -> None
      | Some value, None | None, Some value -> Some value
      | Some a, Some b -> Some (S.union a b))
    old_index new_index

let caller_closure callers seeds =
  let rec visit seen = function
    | [] -> seen
    | name :: rest when S.mem name seen -> visit seen rest
    | name :: rest ->
        let parents = M.find name callers in
        visit (S.add name seen) (List.rev_append (S.elements parents) rest)
  in
  visit S.empty (S.elements seeds)

(* Le funzioni interessate ripartono dal fondo del reticolo; le altre
   conservano i valori della fase precedente. Le unioni sono monotone
   e il numero di risorse presenti nell'input è finito. *)
let recalculate state affected =
  state.summaries <-
    S.fold (fun name map -> M.add name empty map) affected state.summaries;
  let progress = ref true in
  while !progress do
    progress := false;
    S.iter
      (fun name ->
        let fact = M.find name state.facts in
        let next =
          S.fold
            (fun callee effects ->
              let callee_summary =
                match M.find_opt callee state.externals with
                | Some summary -> summary
                | None -> M.find callee state.summaries
              in
              union effects callee_summary)
            fact.calls fact.direct
        in
        if not (equal next (M.find name state.summaries)) then begin
          state.summaries <- M.add name next state.summaries;
          progress := true
        end)
      affected
  done

let json_set set = `List (List.map (fun name -> `String name) (S.elements set))
let json_summary summary =
  `Assoc ["reads", json_set summary.reads; "writes", json_set summary.writes]

let phase state id affected previous queries =
  let changed =
    M.fold
      (fun name current names ->
        if equal current (M.find name previous) then names else S.add name names)
      state.summaries S.empty
  in
  let conflicts =
    List.map
      (fun (left, right) ->
        let a = M.find left state.summaries in
        let b = M.find right state.summaries in
        let conflict =
          S.union (S.inter a.writes b.reads)
            (S.union (S.inter a.reads b.writes) (S.inter a.writes b.writes))
        in
        `Assoc ["left", `String left; "right", `String right;
                "resources", json_set conflict])
      queries
  in
  `Assoc [
    "id", id;
    "summaries", `Assoc (List.map
      (fun (name, summary) -> name, json_summary summary)
      (M.bindings state.summaries));
    "recalculated", json_set affected;
    "changed", json_set changed;
    "conflicts", `List conflicts
  ]

let run document =
  let facts =
    List.fold_left
      (fun map definition ->
        M.add (string_field "name" definition) (extract definition) map)
      M.empty (list_field "functions" document)
  in
  let externals =
    List.fold_left
      (fun map external_definition ->
        let summary = {
          reads = resources (field "reads" external_definition);
          writes = resources (field "writes" external_definition)
        } in
        M.add (string_field "name" external_definition) summary map)
      M.empty (list_field "externals" document)
  in
  let queries =
    List.map
      (fun query -> string_field "left" query, string_field "right" query)
      (list_field "queries" document)
  in
  let state = {
    facts;
    callers = reverse_calls facts;
    summaries = M.map (fun _ -> empty) facts;
    externals
  } in
  let all = M.fold (fun name _ names -> S.add name names) facts S.empty in
  let previous = state.summaries in
  recalculate state all;
  let initial = phase state (`String "initial") all previous queries in
  let updates =
    List.map
      (fun update ->
        (* Tutte le nuove definizioni vengono estratte prima di modificare
           lo stato, poi installate come una singola sostituzione atomica. *)
        let replacements =
          List.map
            (fun definition -> string_field "name" definition, extract definition)
            (list_field "replacements" update)
        in
        let next_facts =
          List.fold_left
            (fun map (name, fact) -> M.add name fact map)
            state.facts replacements
        in
        let next_callers = reverse_calls next_facts in
        let seeds =
          List.fold_left
            (fun names (name, _) -> S.add name names) S.empty replacements
        in
        let affected =
          caller_closure (merge_callers state.callers next_callers) seeds
        in
        let previous = state.summaries in
        state.facts <- next_facts;
        state.callers <- next_callers;
        recalculate state affected;
        phase state (field "id" update) affected previous queries)
      (list_field "updates" document)
  in
  `Assoc ["phases", `List (initial :: updates)]
