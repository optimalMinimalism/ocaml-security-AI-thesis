module S = Set.Make (String)
module M = Map.Make (String)

let member name json = Yojson.Basic.Util.member name json
let string json = Yojson.Basic.Util.to_string json
let list json = Yojson.Basic.Util.to_list json
let field_string name json = string (member name json)
let field_list name json = list (member name json)
let strings xs = List.fold_left (fun acc x -> S.add (string x) acc) S.empty xs
let json_set s = `List (List.map (fun x -> `String x) (S.elements s))

type summary = { reads : S.t; writes : S.t }
type local = { direct : summary; calls : S.t }
type block = { succ : string list; ops : Yojson.Basic.t list }

let empty = { reads = S.empty; writes = S.empty }
let union a b =
  { reads = S.union a.reads b.reads; writes = S.union a.writes b.writes }
let equal a b = S.equal a.reads b.reads && S.equal a.writes b.writes
let summary_json s =
  `Assoc [ ("reads", json_set s.reads); ("writes", json_set s.writes) ]

let extract definition =
  let blocks =
    List.fold_left
      (fun acc block ->
        let id = field_string "id" block in
        let succ = List.map string (field_list "succ" block) in
        let ops = field_list "ops" block in
        M.add id { succ; ops } acc)
      M.empty (field_list "blocks" definition)
  in
  let rec visit pending visited reads writes calls =
    match pending with
    | [] -> { direct = { reads; writes }; calls }
    | id :: rest when S.mem id visited -> visit rest visited reads writes calls
    | id :: rest ->
        let block = M.find id blocks in
        let reads, writes, calls =
          List.fold_left
            (fun (reads, writes, calls) op ->
              match field_string "kind" op with
              | "read" -> (S.add (field_string "resource" op) reads, writes, calls)
              | "write" -> (reads, S.add (field_string "resource" op) writes, calls)
              | "call" -> (reads, writes, S.add (field_string "callee" op) calls)
              | kind -> invalid_arg ("Unknown operation: " ^ kind))
            (reads, writes, calls) block.ops
        in
        visit (List.rev_append block.succ rest) (S.add id visited) reads writes calls
  in
  visit [ field_string "entry" definition ] S.empty S.empty S.empty S.empty

let reverse_index locals =
  M.fold
    (fun caller local index ->
      S.fold
        (fun callee index ->
          let callers = match M.find_opt callee index with Some s -> s | None -> S.empty in
          M.add callee (S.add caller callers) index)
        local.calls index)
    locals M.empty

let caller_closure old_index new_index seeds =
  let callers index name = match M.find_opt name index with Some s -> s | None -> S.empty in
  let rec loop pending seen =
    match pending with
    | [] -> seen
    | name :: rest ->
        let adjacent = S.union (callers old_index name) (callers new_index name) in
        let fresh = S.diff adjacent seen in
        loop (List.rev_append (S.elements fresh) rest) (S.union seen fresh)
  in
  loop (S.elements seeds) seeds

let calculate locals externals previous affected =
  let summaries = ref (S.fold (fun name acc -> M.add name empty acc) affected previous) in
  let changed = ref true in
  while !changed do
    changed := false;
    S.iter
      (fun name ->
        let local = M.find name locals in
        let result =
          S.fold
            (fun callee acc ->
              let effect =
                match M.find_opt callee !summaries with
                | Some summary -> summary
                | None -> M.find callee externals
              in
              union acc effect)
            local.calls local.direct
        in
        if not (equal result (M.find name !summaries)) then begin
          summaries := M.add name result !summaries;
          changed := true
        end)
      affected
  done;
  !summaries

let changed_names previous current affected =
  S.filter (fun name -> not (equal (M.find name previous) (M.find name current))) affected

let phase id summaries recalculated changed queries =
  let conflicts =
    List.map
      (fun (left, right) ->
        let a = M.find left summaries and b = M.find right summaries in
        let resources =
          S.union (S.inter a.writes b.reads)
            (S.union (S.inter a.reads b.writes) (S.inter a.writes b.writes))
        in
        `Assoc [ ("left", `String left); ("right", `String right); ("resources", json_set resources) ])
      queries
  in
  `Assoc
    [ ("id", `String id);
      ("summaries", `Assoc (List.map (fun (name, s) -> (name, summary_json s)) (M.bindings summaries)));
      ("recalculated", json_set recalculated);
      ("changed", json_set changed);
      ("conflicts", `List conflicts) ]

let run document =
  let locals =
    List.fold_left
      (fun acc definition -> M.add (field_string "name" definition) (extract definition) acc)
      M.empty (field_list "functions" document)
  in
  let externals =
    List.fold_left
      (fun acc external_ ->
        let effect = { reads = strings (field_list "reads" external_); writes = strings (field_list "writes" external_) } in
        M.add (field_string "name" external_) effect acc)
      M.empty (field_list "externals" document)
  in
  let queries =
    List.map (fun q -> (field_string "left" q, field_string "right" q)) (field_list "queries" document)
  in
  let all = M.fold (fun name _ acc -> S.add name acc) locals S.empty in
  let initial_empty = M.map (fun _ -> empty) locals in
  let initial_summaries = calculate locals externals initial_empty all in
  let initial_changed = changed_names initial_empty initial_summaries all in
  let initial_phase = phase "initial" initial_summaries all initial_changed queries in
  let _, _, _, reversed_phases =
    List.fold_left
      (fun (locals, index, summaries, phases) update ->
        let replacements = field_list "replacements" update in
        let new_locals, seeds =
          List.fold_left
            (fun (acc, seeds) definition ->
              let name = field_string "name" definition in
              if not (M.mem name locals) then invalid_arg ("Unknown function: " ^ name);
              (M.add name (extract definition) acc, S.add name seeds))
            (locals, S.empty) replacements
        in
        let new_index = reverse_index new_locals in
        let affected = caller_closure index new_index seeds in
        let new_summaries = calculate new_locals externals summaries affected in
        let changed = changed_names summaries new_summaries affected in
        let result = phase (field_string "id" update) new_summaries affected changed queries in
        (new_locals, new_index, new_summaries, result :: phases))
      (locals, reverse_index locals, initial_summaries, [ initial_phase ])
      (field_list "updates" document)
  in
  `Assoc [ ("phases", `List (List.rev reversed_phases)) ]
