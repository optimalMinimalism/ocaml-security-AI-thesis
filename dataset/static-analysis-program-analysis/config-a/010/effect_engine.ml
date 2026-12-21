module S = Set.Make (String)
module M = Map.Make (String)

let field key = function
  | `Assoc fields -> List.assoc key fields
  | _ -> invalid_arg "expected JSON object"

let string = function `String s -> s | _ -> invalid_arg "expected string"
let list = function `List xs -> xs | _ -> invalid_arg "expected array"
let strings json = List.fold_left (fun s x -> S.add (string x) s) S.empty (list json)

type summary = { reads : S.t; writes : S.t }
type info = { direct : summary; calls : S.t }

let empty = { reads = S.empty; writes = S.empty }
let union a b = { reads = S.union a.reads b.reads; writes = S.union a.writes b.writes }
let equal a b = S.equal a.reads b.reads && S.equal a.writes b.writes

let extract json =
  let blocks =
    List.fold_left
      (fun m block -> M.add (string (field "id" block)) block m)
      M.empty (list (field "blocks" json))
  in
  let rec visit pending seen reads writes calls =
    match pending with
    | [] -> { direct = { reads; writes }; calls }
    | id :: rest when S.mem id seen -> visit rest seen reads writes calls
    | id :: rest ->
        let block = M.find id blocks in
        let reads, writes, calls =
          List.fold_left
            (fun (r, w, c) op ->
              match string (field "kind" op) with
              | "read" -> (S.add (string (field "resource" op)) r, w, c)
              | "write" -> (r, S.add (string (field "resource" op)) w, c)
              | "call" -> (r, w, S.add (string (field "callee" op)) c)
              | _ -> invalid_arg "unknown operation")
            (reads, writes, calls) (list (field "ops" block))
        in
        let successors = List.map string (list (field "succ" block)) in
        visit (List.rev_append successors rest) (S.add id seen) reads writes calls
  in
  visit [string (field "entry" json)] S.empty S.empty S.empty S.empty

let reverse_index infos =
  M.fold
    (fun caller info index ->
      S.fold
        (fun callee index ->
          let callers = match M.find_opt callee index with Some s -> s | None -> S.empty in
          M.add callee (S.add caller callers) index)
        info.calls index)
    infos M.empty

let closure old_index new_index seeds =
  let rec loop pending seen =
    match pending with
    | [] -> seen
    | name :: rest when S.mem name seen -> loop rest seen
    | name :: rest ->
        let get index = match M.find_opt name index with Some s -> s | None -> S.empty in
        let callers = S.union (get old_index) (get new_index) in
        loop (S.fold (fun x acc -> x :: acc) callers rest) (S.add name seen)
  in
  loop (S.elements seeds) S.empty

let calculate infos externals previous affected =
  let values = ref (S.fold (fun name m -> M.add name empty m) affected previous) in
  let dirty = ref true in
  while !dirty do
    dirty := false;
    S.iter
      (fun name ->
        let info = M.find name infos in
        let next = S.fold
          (fun callee acc ->
            let value = match M.find_opt callee !values with
              | Some x -> x
              | None -> M.find callee externals
            in
            union acc value)
          info.calls info.direct
        in
        if not (equal next (M.find name !values)) then begin
          values := M.add name next !values;
          dirty := true
        end)
      affected
  done;
  !values

let json_set s = `List (List.map (fun x -> `String x) (S.elements s))
let json_summary s = `Assoc [("reads", json_set s.reads); ("writes", json_set s.writes)]

let phase id summaries recalculated changed queries =
  let conflicts = List.map
    (fun (left, right) ->
      let a = M.find left summaries and b = M.find right summaries in
      let resources = S.union (S.inter a.writes b.reads)
        (S.union (S.inter a.reads b.writes) (S.inter a.writes b.writes)) in
      `Assoc [("left", `String left); ("right", `String right); ("resources", json_set resources)])
    queries in
  `Assoc [
    ("id", id);
    ("summaries", `Assoc (List.map (fun (name, value) -> (name, json_summary value)) (M.bindings summaries)));
    ("recalculated", json_set recalculated);
    ("changed", json_set changed);
    ("conflicts", `List conflicts)
  ]

let run input =
  let infos = List.fold_left
    (fun m fn -> M.add (string (field "name" fn)) (extract fn) m)
    M.empty (list (field "functions" input)) in
  let externals = List.fold_left
    (fun m ext ->
      M.add (string (field "name" ext))
        { reads = strings (field "reads" ext); writes = strings (field "writes" ext) } m)
    M.empty (list (field "externals" input)) in
  let queries = List.map
    (fun q -> (string (field "left" q), string (field "right" q)))
    (list (field "queries" input)) in
  let all = M.fold (fun name _ acc -> S.add name acc) infos S.empty in
  let initial_values = M.map (fun _ -> empty) infos in
  let summaries = calculate infos externals initial_values all in
  let changed = S.filter (fun name -> not (equal (M.find name summaries) empty)) all in
  let initial = phase (`String "initial") summaries all changed queries in
  let _, _, phases = List.fold_left
    (fun (old_infos, old_values, phases) update ->
      let new_infos, replaced = List.fold_left
        (fun (m, names) fn ->
          let name = string (field "name" fn) in
          (M.add name (extract fn) m, S.add name names))
        (old_infos, S.empty) (list (field "replacements" update)) in
      let affected = closure (reverse_index old_infos) (reverse_index new_infos) replaced in
      let new_values = calculate new_infos externals old_values affected in
      let changed = S.filter
        (fun name -> not (equal (M.find name old_values) (M.find name new_values))) affected in
      let result = phase (field "id" update) new_values affected changed queries in
      (new_infos, new_values, result :: phases))
    (infos, summaries, [initial]) (list (field "updates" input)) in
  `Assoc [("phases", `List (List.rev phases))]
