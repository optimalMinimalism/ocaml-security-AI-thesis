module Strings = Map.Make (String)
module String_set = Set.Make (String)

exception Invalid_graph of string

let invalid message = raise (Invalid_graph message)

type edge = {
  id : string;
  source : string;
  target : string;
  meters : Z.t;
  minutes : Z.t;
}

type arc = { destination : string; edge : edge }
type graph = arc list Strings.t

type metric = Meters | Minutes

type route = {
  nodes : string list;
  edges : string list;
  meters : Z.t;
  minutes : Z.t;
}

type search_result = Found of route | Unknown_node | Unreachable

let field name = function
  | `Assoc fields ->
      (match List.filter (fun (key, _) -> key = name) fields with
       | [(_, value)] -> value
       | [] -> invalid ("Campo mancante: " ^ name)
       | _ -> invalid ("Campo duplicato: " ^ name))
  | _ -> invalid "Oggetto JSON atteso"

let array name json =
  match field name json with
  | `List values -> values
  | _ -> invalid ("Array atteso: " ^ name)

let identifier = function
  | `String value when value <> "" -> value
  | _ -> invalid "Identificatore non vuoto atteso"

let positive_integer name json =
  let value =
    match field name json with
    | `Int n -> Z.of_int n
    | `Intlit text ->
        let decimal =
          String.length text > 0
          && String.for_all (function '0' .. '9' -> true | _ -> false) text
        in
        if not decimal then invalid ("Intero positivo atteso: " ^ name);
        (try Z.of_string text with Invalid_argument _ ->
           invalid ("Intero non valido: " ^ name))
    | _ -> invalid ("Intero positivo atteso: " ^ name)
  in
  if Z.sign value <= 0 then invalid ("Peso non positivo: " ^ name);
  value

let of_json json =
  let graph =
    List.fold_left
      (fun graph value ->
        let node = identifier value in
        if Strings.mem node graph then invalid ("Località duplicata: " ^ node);
        Strings.add node [] graph)
      Strings.empty (array "nodes" json)
  in
  let _, graph =
    List.fold_left
      (fun (ids, graph) value ->
        let id = identifier (field "id" value) in
        let source = identifier (field "from" value) in
        let target = identifier (field "to" value) in
        if String_set.mem id ids then invalid ("Collegamento duplicato: " ^ id);
        if not (Strings.mem source graph && Strings.mem target graph) then
          invalid ("Estremo sconosciuto per il collegamento: " ^ id);
        let edge = {
          id; source; target;
          meters = positive_integer "meters" value;
          minutes = positive_integer "minutes" value;
        } in
        let add origin destination graph =
          let existing = Strings.find origin graph in
          Strings.add origin ({ destination; edge } :: existing) graph
        in
        let graph = add source target graph in
        let graph = add target source graph in
        String_set.add id ids, graph)
      (String_set.empty, graph) (array "edges" json)
  in
  graph

let of_string text = of_json (Yojson.Safe.from_string text)

type label = {
  weight : Z.t;
  hops : int;
  edge_ids : string list;
  reversed_nodes : string list;
  total_meters : Z.t;
  total_minutes : Z.t;
}

let rec compare_ids left right =
  match left, right with
  | [], [] -> 0
  | [], _ -> -1
  | _, [] -> 1
  | a :: rest_a, b :: rest_b ->
      let c = String.compare a b in
      if c <> 0 then c else compare_ids rest_a rest_b

let compare_labels a b =
  let c = Z.compare a.weight b.weight in
  if c <> 0 then c
  else
    let c = Int.compare a.hops b.hops in
    if c <> 0 then c else compare_ids a.edge_ids b.edge_ids

module Queue = Set.Make (struct
  type t = label * string
  let compare (a, node_a) (b, node_b) =
    let c = compare_labels a b in
    if c <> 0 then c else String.compare node_a node_b
end)

let find graph ~source ~target ~metric ~closed =
  if not (Strings.mem source graph && Strings.mem target graph) then Unknown_node
  else
    let initial = {
      weight = Z.zero;
      hops = 0;
      edge_ids = [];
      reversed_nodes = [source];
      total_meters = Z.zero;
      total_minutes = Z.zero;
    } in
    let rec search queue best =
      match Queue.min_elt_opt queue with
      | None -> Unreachable
      | Some (current, node) ->
          let queue = Queue.remove (current, node) queue in
          let stale =
            match Strings.find_opt node best with
            | Some known -> compare_labels current known <> 0
            | None -> true
          in
          if stale then search queue best
          else if node = target then
            Found {
              nodes = List.rev current.reversed_nodes;
              edges = current.edge_ids;
              meters = current.total_meters;
              minutes = current.total_minutes;
            }
          else
            let queue, best =
              List.fold_left
                (fun (queue, best) (arc : arc) ->
                  if String_set.mem arc.edge.id closed then queue, best
                  else
                    let edge_weight =
                      match metric with
                      | Meters -> arc.edge.meters
                      | Minutes -> arc.edge.minutes
                    in
                    let candidate = {
                      weight = Z.add current.weight edge_weight;
                      hops = current.hops + 1;
                      edge_ids = current.edge_ids @ [arc.edge.id];
                      reversed_nodes = arc.destination :: current.reversed_nodes;
                      total_meters = Z.add current.total_meters arc.edge.meters;
                      total_minutes = Z.add current.total_minutes arc.edge.minutes;
                    } in
                    let improves =
                      match Strings.find_opt arc.destination best with
                      | None -> true
                      | Some previous -> compare_labels candidate previous < 0
                    in
                    if improves then
                      Queue.add (candidate, arc.destination) queue,
                      Strings.add arc.destination candidate best
                    else queue, best)
                (queue, best) (Strings.find node graph)
            in
            search queue best
    in
    search (Queue.singleton (initial, source)) (Strings.singleton source initial)

let route_json (route : route) =
  let strings values = `List (List.map (fun value -> `String value) values) in
  `Assoc [
    "nodes", strings route.nodes;
    "edges", strings route.edges;
    "meters", `Intlit (Z.to_string route.meters);
    "minutes", `Intlit (Z.to_string route.minutes);
  ]
