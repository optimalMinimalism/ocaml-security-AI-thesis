module S = Set.Make (String)
module M = Map.Make (String)

type component = {
  id : string;
  members : string list;
  recursive : bool;
}

let invalid message = invalid_arg ("Call_graph: " ^ message)

let object_fields = function
  | `Assoc fields -> fields
  | _ -> invalid "atteso un oggetto JSON"

let field name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("campo mancante: " ^ name)

let array = function
  | `List values -> values
  | _ -> invalid "attesa una lista JSON"

let string = function
  | `String value -> value
  | _ -> invalid "atteso un nome stringa"

let string_set value =
  List.fold_left (fun acc item -> S.add (string item) acc)
    S.empty (array value)

let json_strings names =
  `List (List.map (fun name -> `String name) names)

let parse json =
  let fields = object_fields json in
  let graph =
    List.fold_left
      (fun graph definition ->
        let fields = object_fields definition in
        let name = string (field "name" fields) in
        if M.mem name graph then invalid ("definizione duplicata: " ^ name);
        let calls = string_set (field "calls" fields) in
        M.add name calls graph)
      M.empty (array (field "functions" fields))
  in
  let roots = string_set (field "roots" fields) in
  S.iter
    (fun name ->
      if not (M.mem name graph) then invalid ("radice non definita: " ^ name))
    roots;
  graph, roots

(* Prima visita di Kosaraju, con pila esplicita e marcatori di uscita. *)
let finishing_order graph =
  let seen = ref S.empty in
  let order = ref [] in
  let pending = Stack.create () in
  M.iter
    (fun start _ ->
      if not (S.mem start !seen) then begin
        Stack.push (start, false) pending;
        while not (Stack.is_empty pending) do
          let name, exiting = Stack.pop pending in
          if exiting then order := name :: !order
          else if not (S.mem name !seen) then begin
            seen := S.add name !seen;
            Stack.push (name, true) pending;
            S.iter
              (fun next -> Stack.push (next, false) pending)
              (M.find name graph)
          end
        done
      end)
    graph;
  !order

let strongly_connected graph =
  let transpose =
    M.fold
      (fun caller callees acc ->
        S.fold
          (fun callee acc ->
            M.add callee (S.add caller (M.find callee acc)) acc)
          callees acc)
      graph (M.map (fun _ -> S.empty) graph)
  in
  let seen = ref S.empty in
  let components = ref [] in
  let pending = Stack.create () in
  List.iter
    (fun start ->
      if not (S.mem start !seen) then begin
        let members = ref S.empty in
        seen := S.add start !seen;
        Stack.push start pending;
        while not (Stack.is_empty pending) do
          let name = Stack.pop pending in
          members := S.add name !members;
          S.iter
            (fun next ->
              if not (S.mem next !seen) then begin
                seen := S.add next !seen;
                Stack.push next pending
              end)
            (M.find name transpose)
        done;
        let id = S.min_elt !members in
        let recursive =
          S.cardinal !members > 1 || S.mem id (M.find id graph)
        in
        components :=
          { id; members = S.elements !members; recursive } :: !components
      end)
    (finishing_order graph);
  List.sort (fun a b -> String.compare a.id b.id) !components

(* Kahn sul grafo delle componenti con orientamento invertito:
   il conteggio misura quante componenti chiamate devono ancora uscire. *)
let order_components graph components =
  let owner =
    List.fold_left
      (fun acc component ->
        List.fold_left
          (fun acc name -> M.add name component.id acc)
          acc component.members)
      M.empty components
  in
  let empty_sets =
    List.fold_left
      (fun acc component -> M.add component.id S.empty acc)
      M.empty components
  in
  let dependencies =
    M.fold
      (fun caller callees acc ->
        let caller_id = M.find caller owner in
        S.fold
          (fun callee acc ->
            let callee_id = M.find callee owner in
            if caller_id = callee_id then acc
            else
              M.add caller_id
                (S.add callee_id (M.find caller_id acc)) acc)
          callees acc)
      graph empty_sets
  in
  let callers =
    M.fold
      (fun caller callees acc ->
        S.fold
          (fun callee acc ->
            M.add callee (S.add caller (M.find callee acc)) acc)
          callees acc)
      dependencies empty_sets
  in
  let counts = ref (M.map S.cardinal dependencies) in
  let available = ref S.empty in
  M.iter
    (fun id count ->
      if count = 0 then available := S.add id !available)
    !counts;
  let result = ref [] in
  while not (S.is_empty !available) do
    let id = S.min_elt !available in
    available := S.remove id !available;
    result := id :: !result;
    S.iter
      (fun caller ->
        let count = M.find caller !counts - 1 in
        counts := M.add caller count !counts;
        if count = 0 then available := S.add caller !available)
      (M.find id callers)
  done;
  List.rev !result

(* BFS multiradice: radici e successori ordinati fanno visitare i cammini
   di una stessa lunghezza in ordine lessicografico. La prima scoperta
   assegna quindi anche il cammino minimo secondo il criterio richiesto. *)
let shortest_paths graph roots =
  let parents = ref M.empty in
  let pending = Queue.create () in
  S.iter
    (fun root ->
      parents := M.add root None !parents;
      Queue.add root pending)
    roots;
  while not (Queue.is_empty pending) do
    let caller = Queue.take pending in
    S.iter
      (fun callee ->
        if not (M.mem callee !parents) then begin
          parents := M.add callee (Some caller) !parents;
          Queue.add callee pending
        end)
      (M.find caller graph)
  done;
  let rec reconstruct name suffix =
    let suffix = name :: suffix in
    match M.find name !parents with
    | None -> suffix
    | Some parent -> reconstruct parent suffix
  in
  M.mapi (fun name _ -> reconstruct name []) !parents

let analyze json =
  let all_calls, roots = parse json in
  let graph = M.map (S.filter (fun name -> M.mem name all_calls)) all_calls in
  let defined_edges = ref [] in
  let external_edges = ref [] in
  M.iter
    (fun caller callees ->
      S.iter
        (fun callee ->
          let edge = caller, callee in
          if M.mem callee all_calls then
            defined_edges := edge :: !defined_edges
          else external_edges := edge :: !external_edges)
        callees)
    all_calls;
  let edges_json edges =
    let compare_edge (a, b) (c, d) =
      let order = String.compare a c in
      if order = 0 then String.compare b d else order
    in
    `List
      (List.map
         (fun (caller, callee) -> json_strings [caller; callee])
         (List.sort compare_edge edges))
  in
  let paths = shortest_paths graph roots in
  let reachable, unreachable =
    M.fold
      (fun name _ (yes, no) ->
        if M.mem name paths then S.add name yes, no
        else yes, S.add name no)
      graph (S.empty, S.empty)
  in
  let components = strongly_connected graph in
  let components_json =
    `List
      (List.map
         (fun component ->
           `Assoc [
             "id", `String component.id;
             "members", json_strings component.members;
             "recursive", `Bool component.recursive;
           ])
         components)
  in
  `Assoc [
    "defined_edges", edges_json !defined_edges;
    "external_edges", edges_json !external_edges;
    "reachable", json_strings (S.elements reachable);
    "unreachable", json_strings (S.elements unreachable);
    "components", components_json;
    "component_order", json_strings (order_components graph components);
    "shortest_paths",
      `Assoc (List.map (fun (name, path) -> name, json_strings path)
                (M.bindings paths));
  ]
