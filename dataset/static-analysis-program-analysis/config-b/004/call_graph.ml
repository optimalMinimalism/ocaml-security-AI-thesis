module S = Set.Make (String)
module M = Map.Make (String)

let invalid message = invalid_arg ("Call_graph: " ^ message)

let field name = function
  | `Assoc fields ->
      (match List.assoc_opt name fields with
       | Some value -> value
       | None -> invalid ("campo mancante: " ^ name))
  | _ -> invalid "atteso un oggetto"

let as_list = function
  | `List values -> values
  | _ -> invalid "atteso un elenco"

let as_string = function
  | `String value -> value
  | _ -> invalid "attesa una stringa"

let string_set value =
  List.fold_left (fun set item -> S.add (as_string item) set)
    S.empty (as_list value)

let strings values = `List (List.map (fun value -> `String value) values)
let set_json set = strings (S.elements set)
let neighbors graph name = M.find name graph

(* Prima visita di Kosaraju, con pila esplicita per evitare limiti
   legati alla profondita del grafo. *)
let finishing_order graph =
  let visited = ref S.empty in
  let finished = ref [] in
  M.iter (fun start _ ->
    if not (S.mem start !visited) then begin
      let stack = Stack.create () in
      Stack.push (start, false) stack;
      while not (Stack.is_empty stack) do
        let name, exiting = Stack.pop stack in
        if exiting then finished := name :: !finished
        else if not (S.mem name !visited) then begin
          visited := S.add name !visited;
          Stack.push (name, true) stack;
          List.iter (fun target ->
            if not (S.mem target !visited) then
              Stack.push (target, false) stack)
            (List.rev (S.elements (neighbors graph name)))
        end
      done
    end) graph;
  !finished

let strongly_connected graph =
  let reverse = ref (M.map (fun _ -> S.empty) graph) in
  M.iter (fun source targets ->
    S.iter (fun target ->
      reverse := M.add target
        (S.add source (neighbors !reverse target)) !reverse) targets) graph;
  let visited = ref S.empty in
  let components = ref [] in
  List.iter (fun start ->
    if not (S.mem start !visited) then begin
      let members = ref S.empty in
      let stack = Stack.create () in
      visited := S.add start !visited;
      Stack.push start stack;
      while not (Stack.is_empty stack) do
        let name = Stack.pop stack in
        members := S.add name !members;
        S.iter (fun target ->
          if not (S.mem target !visited) then begin
            visited := S.add target !visited;
            Stack.push target stack
          end) (neighbors !reverse name)
      done;
      components := (S.min_elt !members, !members) :: !components
    end) (finishing_order graph);
  List.sort (fun (a, _) (b, _) -> String.compare a b) !components

let component_order graph components =
  let owner = List.fold_left (fun owners (id, members) ->
    S.fold (fun name owners -> M.add name id owners) members owners)
    M.empty components in
  let empty = List.fold_left (fun map (id, _) -> M.add id S.empty map)
    M.empty components in
  let dependencies = ref empty in
  let callers = ref empty in
  M.iter (fun source targets ->
    let source_id = M.find source owner in
    S.iter (fun target ->
      let target_id = M.find target owner in
      if source_id <> target_id then begin
        dependencies := M.add source_id
          (S.add target_id (M.find source_id !dependencies)) !dependencies;
        callers := M.add target_id
          (S.add source_id (M.find target_id !callers)) !callers
      end) targets) graph;
  let remaining = ref (M.map S.cardinal !dependencies) in
  let available = ref (M.fold (fun id count ready ->
    if count = 0 then S.add id ready else ready) !remaining S.empty) in
  let ordered = ref [] in
  while not (S.is_empty !available) do
    let id = S.min_elt !available in
    available := S.remove id !available;
    ordered := id :: !ordered;
    S.iter (fun caller ->
      let count = M.find caller !remaining - 1 in
      remaining := M.add caller count !remaining;
      if count = 0 then available := S.add caller !available)
      (M.find id !callers)
  done;
  List.rev !ordered

(* La BFS parte da radici ordinate ed espande vicini ordinati.
   A ogni profondita i cammini candidati sono quindi visitati in ordine
   lessicografico: la prima scoperta sceglie anche il pareggio richiesto. *)
let shortest_paths graph roots =
  let queue = Queue.create () in
  let parents = ref M.empty in
  S.iter (fun root ->
    parents := M.add root None !parents;
    Queue.add root queue) roots;
  while not (Queue.is_empty queue) do
    let source = Queue.take queue in
    S.iter (fun target ->
      if not (M.mem target !parents) then begin
        parents := M.add target (Some source) !parents;
        Queue.add target queue
      end) (neighbors graph source)
  done;
  let path name =
    let current = ref (Some name) in
    let result = ref [] in
    while Option.is_some !current do
      match !current with
      | None -> ()
      | Some node ->
          result := node :: !result;
          current := M.find node !parents
    done;
    !result
  in
  let reachable = M.fold (fun name _ set -> S.add name set)
    !parents S.empty in
  let paths = M.bindings !parents
    |> List.map (fun (name, _) -> name, strings (path name)) in
  reachable, `Assoc paths

let edges_json graph =
  let reversed = M.fold (fun source targets acc ->
    S.fold (fun target acc ->
      `List [`String source; `String target] :: acc) targets acc)
    graph [] in
  `List (List.rev reversed)

let analyze input =
  let definitions = List.fold_left (fun definitions entry ->
    let name = as_string (field "name" entry) in
    if M.mem name definitions then invalid ("definizione duplicata: " ^ name);
    M.add name (string_set (field "calls" entry)) definitions)
    M.empty (as_list (field "functions" input)) in
  let roots = string_set (field "roots" input) in
  S.iter (fun root ->
    if not (M.mem root definitions) then
      invalid ("radice non definita: " ^ root)) roots;
  let defined_graph = M.map (S.filter (fun name -> M.mem name definitions))
    definitions in
  let external_graph = M.map (S.filter (fun name -> not (M.mem name definitions)))
    definitions in
  let all_defined = M.fold (fun name _ set -> S.add name set)
    definitions S.empty in
  let reachable, paths = shortest_paths defined_graph roots in
  let components = strongly_connected defined_graph in
  let component_json = List.map (fun (id, members) ->
    let recursive = S.cardinal members > 1 ||
      S.mem id (neighbors defined_graph id) in
    `Assoc ["id", `String id;
            "members", set_json members;
            "recursive", `Bool recursive]) components in
  `Assoc [
    "defined_edges", edges_json defined_graph;
    "external_edges", edges_json external_graph;
    "reachable", set_json reachable;
    "unreachable", set_json (S.diff all_defined reachable);
    "components", `List component_json;
    "component_order", strings (component_order defined_graph components);
    "shortest_paths", paths
  ]
