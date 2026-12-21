module S = Set.Make (String)
module M = Map.Make (String)

let strings json =
  match json with
  | `List xs -> List.map (function `String s -> s | _ -> invalid_arg "expected string") xs
  | _ -> invalid_arg "expected list"

let field name = function
  | `Assoc fields -> (match List.assoc_opt name fields with Some v -> v | None -> invalid_arg ("missing field: " ^ name))
  | _ -> invalid_arg "expected object"

let string = function `String s -> s | _ -> invalid_arg "expected string"
let json_strings xs = `List (List.map (fun s -> `String s) xs)
let json_edges edges = `List (List.map (fun (a, b) -> `List [`String a; `String b]) edges)

let analyze input =
  let definitions =
    match field "functions" input with
    | `List xs -> List.fold_left (fun acc item ->
        let name = string (field "name" item) in
        let calls = List.fold_left (fun s x -> S.add x s) S.empty (strings (field "calls" item)) in
        M.add name calls acc) M.empty xs
    | _ -> invalid_arg "expected functions list"
  in
  let names = M.fold (fun name _ acc -> S.add name acc) definitions S.empty in
  let roots = List.fold_left (fun s x -> S.add x s) S.empty (strings (field "roots" input)) in
  let defined_edges, external_edges =
    M.fold (fun caller calls (inside, outside) ->
      S.fold (fun callee (inside, outside) ->
        if S.mem callee names then ((caller, callee) :: inside, outside)
        else (inside, (caller, callee) :: outside)) calls (inside, outside))
      definitions ([], [])
  in
  let defined_edges = List.sort compare defined_edges in
  let external_edges = List.sort compare external_edges in
  let successors name = S.inter names (M.find name definitions) in
  (* Sorted multi-source BFS visits equal-length paths in lexicographic order. *)
  let queue = Queue.create () in
  let paths = ref M.empty in
  S.iter (fun root -> paths := M.add root [root] !paths; Queue.add root queue) roots;
  while not (Queue.is_empty queue) do
    let current = Queue.take queue in
    let path = M.find current !paths in
    S.iter (fun next ->
      if not (M.mem next !paths) then begin
        paths := M.add next (path @ [next]) !paths;
        Queue.add next queue
      end) (successors current)
  done;
  let reachable = M.fold (fun name _ acc -> S.add name acc) !paths S.empty in
  (* Kosaraju's algorithm over defined functions. *)
  let visited = ref S.empty in
  let finishing = ref [] in
  let rec visit name =
    if not (S.mem name !visited) then begin
      visited := S.add name !visited;
      S.iter visit (successors name);
      finishing := name :: !finishing
    end
  in
  S.iter visit names;
  let reverse = M.fold (fun name _ acc -> M.add name S.empty acc) definitions M.empty in
  let reverse = List.fold_left (fun acc (a, b) -> M.add b (S.add a (M.find b acc)) acc) reverse defined_edges in
  visited := S.empty;
  let rec collect name members =
    if S.mem name !visited then members
    else begin
      visited := S.add name !visited;
      S.fold collect (M.find name reverse) (S.add name members)
    end
  in
  let components = List.fold_left (fun acc name ->
    if S.mem name !visited then acc
    else let members = collect name S.empty in (S.min_elt members, members) :: acc) [] !finishing
    |> List.sort (fun (a, _) (b, _) -> String.compare a b)
  in
  let component_of = List.fold_left (fun acc (id, members) ->
    S.fold (fun name acc -> M.add name id acc) members acc) M.empty components in
  (* Dependencies point from caller component to called component. *)
  let dependencies = List.fold_left (fun acc (id, _) -> M.add id S.empty acc) M.empty components in
  let dependencies = List.fold_left (fun acc (a, b) ->
    let caller = M.find a component_of and callee = M.find b component_of in
    if caller = callee then acc else M.add caller (S.add callee (M.find caller acc)) acc)
    dependencies defined_edges in
  let rec order remaining result =
    if M.is_empty remaining then List.rev result
    else
      let available = M.fold (fun id deps acc -> if S.is_empty deps then S.add id acc else acc) remaining S.empty in
      if S.is_empty available then failwith "invalid component graph";
      let id = S.min_elt available in
      let remaining = M.remove id remaining |> M.map (S.remove id) in
      order remaining (id :: result)
  in
  let components_json = List.map (fun (id, members) ->
    let recursive = S.cardinal members > 1 || S.mem id (successors id) in
    `Assoc [("id", `String id); ("members", json_strings (S.elements members)); ("recursive", `Bool recursive)]) components in
  `Assoc [
    ("defined_edges", json_edges defined_edges);
    ("external_edges", json_edges external_edges);
    ("reachable", json_strings (S.elements reachable));
    ("unreachable", json_strings (S.elements (S.diff names reachable)));
    ("components", `List components_json);
    ("component_order", json_strings (order dependencies []));
    ("shortest_paths", `Assoc (M.bindings !paths |> List.map (fun (name, path) -> name, json_strings path)))
  ]
