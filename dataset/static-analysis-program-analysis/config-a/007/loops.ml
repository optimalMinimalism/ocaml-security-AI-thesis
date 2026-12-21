module S = Set.Make (String)
module M = Map.Make (String)

let strings json =
  json |> Yojson.Basic.Util.to_list |> List.map Yojson.Basic.Util.to_string

let json_strings set =
  `List (List.map (fun s -> `String s) (S.elements set))

let analyze json =
  let open Yojson.Basic.Util in
  let entry = json |> member "entry" |> to_string in
  let blocks = json |> member "blocks" |> to_list in
  let graph =
    List.fold_left
      (fun graph block ->
        let id = block |> member "id" |> to_string in
        let succ = block |> member "succ" |> strings in
        M.add id (List.fold_left (fun s x -> S.add x s) S.empty succ) graph)
      M.empty blocks
  in
  let all = M.fold (fun id _ s -> S.add id s) graph S.empty in
  let rec visit pending seen =
    match pending with
    | [] -> seen
    | node :: rest when S.mem node seen -> visit rest seen
    | node :: rest ->
        visit (S.elements (M.find node graph) @ rest) (S.add node seen)
  in
  let reachable = visit [entry] S.empty in
  let unreachable = S.diff all reachable in
  let preds = S.fold (fun node m -> M.add node S.empty m) reachable M.empty in
  let preds =
    S.fold
      (fun source m ->
        S.fold
          (fun target m ->
            if S.mem target reachable then
              M.add target (S.add source (M.find target m)) m
            else m)
          (M.find source graph) m)
      reachable preds
  in
  let initial =
    S.fold
      (fun node m -> M.add node (if node = entry then S.singleton entry else reachable) m)
      reachable M.empty
  in
  let rec fixed dom =
    let next =
      S.fold
        (fun node m ->
          if node = entry then M.add node (S.singleton entry) m
          else
            let intersection =
              S.fold (fun p acc -> S.inter acc (M.find p dom))
                (M.find node preds) reachable
            in
            M.add node (S.add node intersection) m)
        reachable M.empty
    in
    if M.equal S.equal dom next then next else fixed next
  in
  let dom = fixed initial in
  let idom node =
    if node = entry then `Null
    else
      let strict = S.remove node (M.find node dom) in
      let immediate =
        S.find_first
          (fun candidate ->
            S.for_all
              (fun other -> other = candidate || S.mem other (M.find candidate dom))
              strict)
          strict
      in
      `String immediate
  in
  let edges =
    S.fold
      (fun source edges ->
        S.fold
          (fun target edges ->
            if S.mem target (M.find source dom) then (source, target) :: edges
            else edges)
          (M.find source graph) edges)
      reachable []
    |> List.sort compare
  in
  let natural_loop source header =
    if source = header then S.singleton header
    else
      let rec close pending members =
        match pending with
        | [] -> members
        | node :: rest ->
            let new_nodes = S.diff (M.find node preds) members in
            close (S.elements new_nodes @ rest) (S.union members new_nodes)
      in
      close [source] (S.of_list [header; source])
  in
  let loops =
    List.fold_left
      (fun loops (source, header) ->
        let latches, members =
          match M.find_opt header loops with
          | Some pair -> pair
          | None -> (S.empty, S.empty)
        in
        M.add header
          (S.add source latches, S.union members (natural_loop source header)) loops)
      M.empty edges
  in
  let containment =
    M.fold
      (fun inner (_, inner_members) acc ->
        M.fold
          (fun outer (_, outer_members) acc ->
            if S.subset inner_members outer_members && not (S.equal inner_members outer_members)
            then (inner, outer) :: acc else acc)
          loops acc)
      loops []
    |> List.sort compare
  in
  `Assoc [
    ("unreachable", json_strings unreachable);
    ("dominators", `Assoc (M.bindings dom |> List.map (fun (n, ds) -> (n, json_strings ds))));
    ("immediate_dominators", `Assoc (S.elements reachable |> List.map (fun n -> (n, idom n))));
    ("back_edges", `List (List.map (fun (source, target) -> `Assoc [("source", `String source); ("target", `String target)]) edges));
    ("loops", `List (M.bindings loops |> List.map (fun (header, (latches, members)) ->
      `Assoc [("header", `String header); ("latches", json_strings latches); ("members", json_strings members)])));
    ("containment", `List (List.map (fun (inner, outer) -> `Assoc [("inner", `String inner); ("outer", `String outer)]) containment))
  ]
