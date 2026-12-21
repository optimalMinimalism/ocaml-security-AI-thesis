module S = Set.Make (String)
module M = Map.Make (String)

type loop = { header : string; latches : S.t; members : S.t }

let invalid message = invalid_arg ("Loops: " ^ message)

let object_fields = function
  | `Assoc fields -> fields
  | _ -> invalid "expected an object"

let field name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("missing field " ^ name)

let string = function
  | `String value -> value
  | _ -> invalid "expected a string identifier"

let list = function
  | `List values -> values
  | _ -> invalid "expected an array"

let parse json =
  let fields = object_fields json in
  let entry = string (field "entry" fields) in
  let graph =
    List.fold_left
      (fun graph block ->
        let fields = object_fields block in
        let id = string (field "id" fields) in
        if M.mem id graph then invalid ("duplicate block " ^ id);
        let successors =
          list (field "succ" fields)
          |> List.fold_left (fun set value -> S.add (string value) set) S.empty
        in
        M.add id successors graph)
      M.empty (list (field "blocks" fields))
  in
  if not (M.mem entry graph) then invalid "entry does not exist";
  M.iter
    (fun _ successors ->
      S.iter
        (fun id ->
          if not (M.mem id graph) then invalid ("unknown successor " ^ id))
        successors)
    graph;
  (entry, graph)

let reachable_from entry graph =
  let visited = ref S.empty in
  let pending = Stack.create () in
  Stack.push entry pending;
  while not (Stack.is_empty pending) do
    let node = Stack.pop pending in
    if not (S.mem node !visited) then begin
      visited := S.add node !visited;
      S.iter (fun next -> Stack.push next pending) (M.find node graph)
    end
  done;
  !visited

let predecessors reachable graph =
  let initial = S.fold (fun node acc -> M.add node S.empty acc) reachable M.empty in
  S.fold
    (fun source acc ->
      S.fold
        (fun target acc ->
          if S.mem target reachable then
            M.add target (S.add source (M.find target acc)) acc
          else acc)
        (M.find source graph) acc)
    reachable initial

let compute_dominators entry reachable predecessors =
  let dom = ref
    (S.fold
       (fun node acc ->
         M.add node (if node = entry then S.singleton entry else reachable) acc)
       reachable M.empty)
  in
  let changed = ref true in
  while !changed do
    changed := false;
    S.iter
      (fun node ->
        if node <> entry then begin
          let intersection =
            S.fold
              (fun predecessor acc -> S.inter acc (M.find predecessor !dom))
              (M.find node predecessors) reachable
          in
          let updated = S.add node intersection in
          if not (S.equal updated (M.find node !dom)) then begin
            dom := M.add node updated !dom;
            changed := true
          end
        end)
      reachable
  done;
  !dom

let immediate_dominator entry dom node =
  if node = entry then `Null
  else
    let strict = S.remove node (M.find node dom) in
    (* The closest strict dominator is dominated by every other strict
       dominator. Strict dominators of a reachable node form a chain. *)
    let candidates =
      S.filter
        (fun candidate ->
          S.subset (S.remove candidate strict) (M.find candidate dom))
        strict
    in
    match S.elements candidates with
    | [candidate] -> `String candidate
    | _ -> failwith "Loops: inconsistent dominator relation"

let natural_loop predecessors source header =
  if source = header then S.singleton header
  else begin
    let members = ref (S.singleton header) in
    let pending = Stack.create () in
    Stack.push source pending;
    while not (Stack.is_empty pending) do
      let node = Stack.pop pending in
      if not (S.mem node !members) then begin
        members := S.add node !members;
        (* The header was marked before traversal, so it is never crossed. *)
        S.iter (fun pred -> Stack.push pred pending) (M.find node predecessors)
      end
    done;
    !members
  end

let json_set set =
  `List (List.map (fun id -> `String id) (S.elements set))

let analyze json =
  let entry, graph = parse json in
  let all = M.fold (fun id _ acc -> S.add id acc) graph S.empty in
  let reachable = reachable_from entry graph in
  let preds = predecessors reachable graph in
  let dom = compute_dominators entry reachable preds in
  let edges =
    S.fold
      (fun source acc ->
        S.fold
          (fun target acc ->
            if S.mem target reachable && S.mem target (M.find source dom)
            then (source, target) :: acc
            else acc)
          (M.find source graph) acc)
      reachable []
    |> List.sort (fun (u, h) (v, k) ->
           let order = String.compare u v in
           if order = 0 then String.compare h k else order)
  in
  let loops =
    List.fold_left
      (fun acc (source, header) ->
        let members = natural_loop preds source header in
        let merged =
          match M.find_opt header acc with
          | None -> { header; latches = S.singleton source; members }
          | Some previous ->
              { header;
                latches = S.add source previous.latches;
                members = S.union members previous.members }
        in
        M.add header merged acc)
      M.empty edges
    |> M.bindings |> List.map snd
  in
  let containment =
    List.concat_map
      (fun inner ->
        List.filter_map
          (fun outer ->
            if S.subset inner.members outer.members
               && not (S.equal inner.members outer.members)
            then Some (`Assoc ["inner", `String inner.header;
                               "outer", `String outer.header])
            else None)
          loops)
      loops
  in
  `Assoc [
    "unreachable", json_set (S.diff all reachable);
    "dominators", `Assoc (M.bindings dom |> List.map (fun (id, set) -> id, json_set set));
    "immediate_dominators", `Assoc
      (S.elements reachable |> List.map (fun id -> id, immediate_dominator entry dom id));
    "back_edges", `List
      (List.map (fun (source, target) ->
         `Assoc ["source", `String source; "target", `String target]) edges);
    "loops", `List
      (List.map (fun loop ->
         `Assoc ["header", `String loop.header;
                 "latches", json_set loop.latches;
                 "members", json_set loop.members]) loops);
    "containment", `List containment
  ]
