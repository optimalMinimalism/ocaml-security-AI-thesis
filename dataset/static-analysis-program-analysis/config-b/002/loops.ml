module S = Set.Make (String)
module M = Map.Make (String)

let fail message = invalid_arg ("Loops: " ^ message)

let fields = function
  | `Assoc xs -> xs
  | _ -> fail "atteso un oggetto JSON"

let field name xs =
  match List.filter (fun (key, _) -> key = name) xs with
  | [(_, value)] -> value
  | [] -> fail ("campo mancante: " ^ name)
  | _ -> fail ("campo duplicato: " ^ name)

let string = function
  | `String s -> s
  | _ -> fail "atteso un identificatore stringa"

let list = function
  | `List xs -> xs
  | _ -> fail "attesa una lista"

let json_set s = `List (List.map (fun x -> `String x) (S.elements s))

let parse json =
  let root = fields json in
  let entry = string (field "entry" root) in
  let graph =
    List.fold_left
      (fun graph block ->
        let block = fields block in
        let id = string (field "id" block) in
        if M.mem id graph then fail ("blocco duplicato: " ^ id);
        let successors =
          list (field "succ" block)
          |> List.fold_left (fun set x -> S.add (string x) set) S.empty
        in
        M.add id successors graph)
      M.empty (list (field "blocks" root))
  in
  if not (M.mem entry graph) then fail "entry inesistente";
  M.iter
    (fun _ successors ->
      S.iter
        (fun id ->
          if not (M.mem id graph) then fail ("successore inesistente: " ^ id))
        successors)
    graph;
  (entry, graph)

let reachable_from entry graph =
  let work = Stack.create () in
  let visited = ref S.empty in
  Stack.push entry work;
  while not (Stack.is_empty work) do
    let node = Stack.pop work in
    if not (S.mem node !visited) then begin
      visited := S.add node !visited;
      S.iter (fun succ -> Stack.push succ work) (M.find node graph)
    end
  done;
  !visited

let predecessors reachable graph =
  let initial = S.fold (fun node m -> M.add node S.empty m) reachable M.empty in
  S.fold
    (fun source pred ->
      S.fold
        (fun target pred ->
          if S.mem target reachable then
            M.add target (S.add source (M.find target pred)) pred
          else pred)
        (M.find source graph) pred)
    reachable initial

let dominators entry reachable pred =
  let dom = ref
    (S.fold
       (fun node m ->
         M.add node (if node = entry then S.singleton entry else reachable) m)
       reachable M.empty)
  in
  let changed = ref true in
  while !changed do
    changed := false;
    S.iter
      (fun node ->
        if node <> entry then begin
          let common =
            S.fold
              (fun p common -> S.inter common (M.find p !dom))
              (M.find node pred) reachable
          in
          let updated = S.add node common in
          if not (S.equal updated (M.find node !dom)) then begin
            dom := M.add node updated !dom;
            changed := true
          end
        end)
      reachable
  done;
  !dom

let immediate_dominator entry node dom =
  if node = entry then `Null
  else
    let strict = S.remove node (M.find node dom) in
    let candidates =
      S.filter
        (fun candidate ->
          S.for_all
            (fun other -> S.mem other (M.find candidate dom))
            strict)
        strict
    in
    match S.elements candidates with
    | [id] -> `String id
    | _ -> failwith "Loops: dominatore immediato non univoco"

let natural_loop source header pred =
  let members = ref (S.singleton header) in
  let work = Stack.create () in
  if source <> header then begin
    members := S.add source !members;
    Stack.push source work
  end;
  while not (Stack.is_empty work) do
    let node = Stack.pop work in
    S.iter
      (fun p ->
        if not (S.mem p !members) then begin
          members := S.add p !members;
          Stack.push p work
        end)
      (M.find node pred)
  done;
  !members

let analyze json =
  let entry, graph = parse json in
  let reachable = reachable_from entry graph in
  let all = M.fold (fun node _ set -> S.add node set) graph S.empty in
  let pred = predecessors reachable graph in
  let dom = dominators entry reachable pred in
  let edges =
    S.fold
      (fun source edges ->
        S.fold
          (fun target edges ->
            if S.mem target reachable && S.mem target (M.find source dom) then
              (source, target) :: edges
            else edges)
          (M.find source graph) edges)
      reachable []
    |> List.sort (fun (s1, t1) (s2, t2) ->
           let c = String.compare s1 s2 in
           if c <> 0 then c else String.compare t1 t2)
  in
  let merged =
    List.fold_left
      (fun loops (source, header) ->
        let members = natural_loop source header pred in
        let old_latches, old_members =
          match M.find_opt header loops with
          | None -> (S.empty, S.empty)
          | Some pair -> pair
        in
        M.add header
          (S.add source old_latches, S.union members old_members) loops)
      M.empty edges
  in
  let loops = M.bindings merged in
  let containment =
    List.concat_map
      (fun (inner, (_, inner_members)) ->
        List.filter_map
          (fun (outer, (_, outer_members)) ->
            if S.subset inner_members outer_members
               && not (S.equal inner_members outer_members)
            then Some (`Assoc [("inner", `String inner); ("outer", `String outer)])
            else None)
          loops)
      loops
  in
  `Assoc [
    ("unreachable", json_set (S.diff all reachable));
    ("dominators", `Assoc
       (List.map (fun node -> (node, json_set (M.find node dom)))
          (S.elements reachable)));
    ("immediate_dominators", `Assoc
       (List.map
          (fun node -> (node, immediate_dominator entry node dom))
          (S.elements reachable)));
    ("back_edges", `List
       (List.map
          (fun (source, target) ->
            `Assoc [("source", `String source); ("target", `String target)])
          edges));
    ("loops", `List
       (List.map
          (fun (header, (latches, members)) ->
            `Assoc [
              ("header", `String header);
              ("latches", json_set latches);
              ("members", json_set members)
            ])
          loops));
    ("containment", `List containment)
  ]
