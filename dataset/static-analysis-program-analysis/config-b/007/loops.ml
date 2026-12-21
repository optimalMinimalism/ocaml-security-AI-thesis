module S = Set.Make (String)
module M = Map.Make (String)

let field name = function
  | `Assoc fields -> List.assoc name fields
  | _ -> invalid_arg "expected JSON object"

let string = function
  | `String s -> s
  | _ -> invalid_arg "expected JSON string"

let list = function
  | `List xs -> xs
  | _ -> invalid_arg "expected JSON array"

let json_set s = `List (List.map (fun x -> `String x) (S.elements s))

let analyze input =
  let entry = string (field "entry" input) in
  let blocks = list (field "blocks" input) in
  let graph =
    List.fold_left
      (fun graph block ->
        let id = string (field "id" block) in
        let succ =
          List.fold_left (fun s x -> S.add (string x) s) S.empty
            (list (field "succ" block))
        in
        if M.mem id graph then invalid_arg "duplicate block id";
        M.add id succ graph)
      M.empty blocks
  in
  if not (M.mem entry graph) then invalid_arg "entry does not exist";
  M.iter
    (fun _ succ ->
      S.iter (fun id -> if not (M.mem id graph) then invalid_arg "unknown successor") succ)
    graph;
  let rec reach pending seen =
    match pending with
    | [] -> seen
    | node :: rest when S.mem node seen -> reach rest seen
    | node :: rest ->
        reach (S.elements (M.find node graph) @ rest) (S.add node seen)
  in
  let reachable = reach [entry] S.empty in
  let all = M.fold (fun id _ acc -> S.add id acc) graph S.empty in
  let predecessors =
    let initial = S.fold (fun id m -> M.add id S.empty m) reachable M.empty in
    S.fold
      (fun source m ->
        S.fold
          (fun target m ->
            if S.mem target reachable then
              M.add target (S.add source (M.find target m)) m
            else m)
          (M.find source graph) m)
      reachable initial
  in
  let initial_doms =
    S.fold
      (fun id m -> M.add id (if id = entry then S.singleton entry else reachable) m)
      reachable M.empty
  in
  let rec fixed doms =
    let next =
      S.fold
        (fun id m ->
          if id = entry then M.add id (S.singleton entry) m
          else
            let preds = S.elements (M.find id predecessors) in
            let common =
              match preds with
              | [] -> S.empty
              | first :: rest ->
                  List.fold_left (fun acc p -> S.inter acc (M.find p doms))
                    (M.find first doms) rest
            in
            M.add id (S.add id common) m)
        reachable M.empty
    in
    if M.equal S.equal doms next then next else fixed next
  in
  let doms = fixed initial_doms in
  let idom id =
    if id = entry then `Null
    else
      let strict = S.remove id (M.find id doms) in
      let candidates =
        S.filter
          (fun d -> S.for_all (fun other -> other = d || S.mem other (M.find d doms)) strict)
          strict
      in
      match S.elements candidates with
      | [d] -> `String d
      | _ -> failwith "immediate dominator invariant violated"
  in
  let back_edges =
    S.fold
      (fun source edges ->
        S.fold
          (fun target edges ->
            if S.mem target reachable && S.mem target (M.find source doms)
            then (source, target) :: edges else edges)
          (M.find source graph) edges)
      reachable []
    |> List.sort compare
  in
  let natural_loop source header =
    if source = header then S.singleton header
    else
      let rec visit pending members =
        match pending with
        | [] -> members
        | node :: rest ->
            let members, pending =
              S.fold
                (fun p (members, pending) ->
                  if S.mem p members then (members, pending)
                  else (S.add p members, p :: pending))
                (M.find node predecessors) (members, rest)
            in
            visit pending members
      in
      visit [source] (S.of_list [header; source])
  in
  let loops =
    List.fold_left
      (fun loops (source, header) ->
        let latches, members =
          match M.find_opt header loops with
          | None -> (S.empty, S.empty)
          | Some pair -> pair
        in
        M.add header
          (S.add source latches, S.union members (natural_loop source header)) loops)
      M.empty back_edges
  in
  let containment =
    M.bindings loops
    |> List.concat_map (fun (inner, (_, inner_members)) ->
           M.bindings loops
           |> List.filter_map (fun (outer, (_, outer_members)) ->
                  if S.subset inner_members outer_members && not (S.equal inner_members outer_members)
                  then Some (`Assoc [("inner", `String inner); ("outer", `String outer)])
                  else None))
  in
  `Assoc
    [ ("unreachable", json_set (S.diff all reachable));
      ("dominators", `Assoc (M.bindings doms |> List.map (fun (id, ds) -> (id, json_set ds))));
      ("immediate_dominators", `Assoc (S.elements reachable |> List.map (fun id -> (id, idom id))));
      ("back_edges", `List (List.map (fun (source, target) -> `Assoc [("source", `String source); ("target", `String target)]) back_edges));
      ("loops", `List (M.bindings loops |> List.map (fun (header, (latches, members)) ->
          `Assoc [("header", `String header); ("latches", json_set latches); ("members", json_set members)])));
      ("containment", `List containment) ]
