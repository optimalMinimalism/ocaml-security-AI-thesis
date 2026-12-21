module S = Set.Make (String)
module M = Map.Make (String)

let field name = function
  | `Assoc fields -> (match List.assoc_opt name fields with
      | Some value -> value
      | None -> invalid_arg ("missing field: " ^ name))
  | _ -> invalid_arg "expected an object"

let string = function
  | `String s -> s
  | _ -> invalid_arg "expected a string"

let list = function
  | `List xs -> xs
  | _ -> invalid_arg "expected a list"

let strings json = List.map string (list json)
let set_of_list xs = List.fold_left (fun set x -> S.add x set) S.empty xs
let json_strings xs = `List (List.map (fun x -> `String x) xs)
let json_edge (a, b) = `List [`String a; `String b]

let analyze input =
  let definitions = list (field "functions" input) in
  let graph = List.fold_left (fun graph definition ->
    let name = string (field "name" definition) in
    if M.mem name graph then invalid_arg ("duplicate function: " ^ name);
    M.add name (set_of_list (strings (field "calls" definition))) graph
  ) M.empty definitions in
  let names = M.fold (fun name _ acc -> S.add name acc) graph S.empty in
  let roots = set_of_list (strings (field "roots" input)) in
  S.iter (fun root ->
    if not (S.mem root names) then invalid_arg ("undefined root: " ^ root)
  ) roots;
  let defined_graph = M.map (fun calls -> S.inter calls names) graph in
  let defined_edges, external_edges = M.fold (fun caller calls (inside, outside) ->
    S.fold (fun callee (inside, outside) ->
      if S.mem callee names then ((caller, callee) :: inside, outside)
      else (inside, (caller, callee) :: outside)
    ) calls (inside, outside)
  ) graph ([], []) in
  let defined_edges = List.sort compare defined_edges in
  let external_edges = List.sort compare external_edges in
  (* Sorted multi-source BFS discovers equal-length paths in lexicographic order. *)
  let paths = ref M.empty in
  let queue = Queue.create () in
  S.iter (fun root ->
    paths := M.add root [root] !paths;
    Queue.add root queue
  ) roots;
  while not (Queue.is_empty queue) do
    let caller = Queue.take queue in
    let reversed_path = M.find caller !paths in
    S.iter (fun callee ->
      if not (M.mem callee !paths) then begin
        paths := M.add callee (callee :: reversed_path) !paths;
        Queue.add callee queue
      end
    ) (M.find caller defined_graph)
  done;
  let reachable = M.fold (fun name _ acc -> S.add name acc) !paths S.empty in
  (* Kosaraju's algorithm over all defined functions. *)
  let reverse_graph = M.fold (fun caller callees reverse ->
    S.fold (fun callee reverse ->
      M.add callee (S.add caller (M.find callee reverse)) reverse
    ) callees reverse
  ) defined_graph (M.map (fun _ -> S.empty) graph) in
  let visited = ref S.empty in
  let finish = ref [] in
  let rec visit node =
    if not (S.mem node !visited) then begin
      visited := S.add node !visited;
      S.iter visit (M.find node defined_graph);
      finish := node :: !finish
    end
  in
  S.iter visit names;
  visited := S.empty;
  let rec collect node members =
    if S.mem node !visited then members
    else begin
      visited := S.add node !visited;
      S.fold collect (M.find node reverse_graph) (S.add node members)
    end
  in
  let components = ref M.empty in
  List.iter (fun node ->
    if not (S.mem node !visited) then begin
      let members = collect node S.empty in
      components := M.add (S.min_elt members) members !components
    end
  ) !finish;
  let component_of = M.fold (fun id members mapping ->
    S.fold (fun name mapping -> M.add name id mapping) members mapping
  ) !components M.empty in
  (* A component is available when every distinct component it calls is done. *)
  let dependencies = List.fold_left (fun deps (caller, callee) ->
    let from_id = M.find caller component_of in
    let to_id = M.find callee component_of in
    if from_id = to_id then deps
    else M.add from_id (S.add to_id (M.find from_id deps)) deps
  ) (M.map (fun _ -> S.empty) !components) defined_edges in
  let rec order remaining result =
    if M.is_empty remaining then List.rev result
    else begin
      let available = M.fold (fun id deps acc ->
        if S.is_empty deps then S.add id acc else acc
      ) remaining S.empty in
      if S.is_empty available then failwith "component graph contains a cycle";
      let id = S.min_elt available in
      let remaining = M.remove id remaining |> M.map (S.remove id) in
      order remaining (id :: result)
    end
  in
  let component_json id members =
    let recursive = S.cardinal members > 1 ||
      S.mem id (M.find id defined_graph) in
    `Assoc ["id", `String id; "members", json_strings (S.elements members);
            "recursive", `Bool recursive]
  in
  `Assoc [
    "defined_edges", `List (List.map json_edge defined_edges);
    "external_edges", `List (List.map json_edge external_edges);
    "reachable", json_strings (S.elements reachable);
    "unreachable", json_strings (S.elements (S.diff names reachable));
    "components", `List (List.map (fun (id, members) -> component_json id members)
                            (M.bindings !components));
    "component_order", json_strings (order dependencies []);
    "shortest_paths", `Assoc (List.map (fun (name, path) ->
      (name, json_strings (List.rev path))
    ) (M.bindings !paths))
  ]
