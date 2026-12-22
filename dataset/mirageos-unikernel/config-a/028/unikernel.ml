open Lwt.Infix

module Strings = Map.Make (String)
module String_set = Set.Make (String)

type edge = {
  id : string;
  destination : string;
  meters : Z.t;
  minutes : Z.t;
}

type graph = edge list Strings.t

type metric = Meters | Minutes

type label = {
  weight : Z.t;
  hops : int;
  ids : string list;
  reversed_nodes : string list;
  meters : Z.t;
  minutes : Z.t;
}

exception Invalid_graph of string

let invalid message = raise (Invalid_graph message)

let object_fields = function
  | `Assoc fields ->
      let _ = List.fold_left (fun seen (key, _) ->
        if String_set.mem key seen then invalid ("duplicate field: " ^ key);
        String_set.add key seen) String_set.empty fields in
      fields
  | _ -> invalid "expected JSON object"

let field key fields =
  match List.assoc_opt key fields with
  | Some value -> value
  | None -> invalid ("missing field: " ^ key)

let string = function
  | `String value -> value
  | _ -> invalid "expected string"

let array = function
  | `List values -> values
  | _ -> invalid "expected array"

let positive_integer json =
  let value = match json with
    | `Int n -> Z.of_int n
    | `Intlit s ->
        (try Z.of_string s with Invalid_argument _ -> invalid "invalid integer")
    | _ -> invalid "expected integer"
  in
  if Z.sign value <= 0 then invalid "weights must be positive";
  value

let parse_graph text : graph =
  let root = object_fields (Yojson.Safe.from_string text) in
  let graph = List.fold_left (fun graph json ->
    let node = string json in
    if Strings.mem node graph then invalid ("duplicate node: " ^ node);
    Strings.add node [] graph)
    Strings.empty (array (field "nodes" root)) in
  let _, graph = List.fold_left (fun (ids, graph) json ->
    let fields = object_fields json in
    let id = string (field "id" fields) in
    let source = string (field "from" fields) in
    let destination = string (field "to" fields) in
    let meters = positive_integer (field "meters" fields) in
    let minutes = positive_integer (field "minutes" fields) in
    if String_set.mem id ids then invalid ("duplicate edge: " ^ id);
    if not (Strings.mem source graph && Strings.mem destination graph) then
      invalid ("unknown endpoint for edge: " ^ id);
    let add source destination graph =
      let edge = { id; destination; meters; minutes } in
      Strings.add source (edge :: Strings.find source graph) graph
    in
    let graph = add destination source (add source destination graph) in
    String_set.add id ids, graph)
    (String_set.empty, graph) (array (field "edges" root)) in
  graph

let compare_label a b =
  let order = Z.compare a.weight b.weight in
  if order <> 0 then order else
  let order = Int.compare a.hops b.hops in
  if order <> 0 then order else
  List.compare String.compare a.ids b.ids

(* Dijkstra: each request owns its frontier and settled set. The shared
   adjacency map is immutable. Labels use the complete tie-breaking order. *)
let shortest_path graph ~source ~destination ~metric ~closed =
  let initial = {
    weight = Z.zero; hops = 0; ids = [];
    reversed_nodes = [source]; meters = Z.zero; minutes = Z.zero;
  } in
  let rec search settled frontier =
    let best = Strings.fold (fun node label best ->
      match best with
      | None -> Some (node, label)
      | Some (_, previous) when compare_label label previous < 0 ->
          Some (node, label)
      | _ -> best) frontier None in
    match best with
    | None -> None
    | Some (node, label) when node = destination -> Some label
    | Some (node, label) ->
        let settled = String_set.add node settled in
        let frontier = Strings.remove node frontier in
        let frontier = List.fold_left (fun frontier (edge : edge) ->
          if String_set.mem edge.id closed ||
             String_set.mem edge.destination settled then frontier
          else
            let increment = match metric with
              | Meters -> edge.meters
              | Minutes -> edge.minutes
            in
            let candidate = {
              weight = Z.add label.weight increment;
              hops = label.hops + 1;
              ids = label.ids @ [edge.id];
              reversed_nodes = edge.destination :: label.reversed_nodes;
              meters = Z.add label.meters edge.meters;
              minutes = Z.add label.minutes edge.minutes;
            } in
            match Strings.find_opt edge.destination frontier with
            | Some old when compare_label candidate old >= 0 -> frontier
            | _ -> Strings.add edge.destination candidate frontier)
          frontier (Strings.find node graph) in
        search settled frontier
  in
  search String_set.empty (Strings.singleton source initial)

let json_integer value = `Intlit (Z.to_string value)
let json_strings values = `List (List.map (fun value -> `String value) values)

let route_json label =
  `Assoc [
    "nodes", json_strings (List.rev label.reversed_nodes);
    "edges", json_strings label.ids;
    "meters", json_integer label.meters;
    "minutes", json_integer label.minutes;
  ]

let reason value = `Assoc ["reason", `String value]

(* Reject duplicates as ambiguous input, including repeated closed parameters. *)
let single query name =
  match List.filter (fun (key, _) -> key = name) query with
  | [(_, [value])] -> Some value
  | _ -> None

let closed_edges query =
  match List.filter (fun (key, _) -> key = "closed") query with
  | [] -> Some String_set.empty
  | [(_, [value])] ->
      Some (List.fold_left (fun ids id ->
        if id = "" then ids else String_set.add id ids)
        String_set.empty (String.split_on_char ',' value))
  | _ -> None

let handle graph request =
  let uri = Cohttp.Request.uri request in
  if Uri.path uri <> "/route" then `Not_found, reason "not_found"
  else if Cohttp.Request.meth request <> `GET then
    `Method_not_allowed, reason "method_not_allowed"
  else
    let query = Uri.query uri in
    match single query "from", single query "to", single query "metric",
          closed_edges query with
    | Some source, Some destination, Some metric, Some closed
        when source <> "" && destination <> "" ->
        let metric = match metric with
          | "meters" -> Some Meters
          | "minutes" -> Some Minutes
          | _ -> None
        in
        (match metric with
         | None -> `Bad_request, reason "bad_request"
         | Some metric ->
             if not (Strings.mem source graph && Strings.mem destination graph)
             then `Not_found, reason "unknown_node"
             else match shortest_path graph ~source ~destination ~metric ~closed with
               | None -> `Not_found, reason "unreachable"
               | Some label -> `OK, route_json label)
    | _ -> `Bad_request, reason "bad_request"

module Main
    (Stack : Mirage_stack.V4V6)
    (KV : Mirage_kv.RO)
    (Http : Cohttp_lwt.S.Server) = struct

  let start (_stack : Stack.t) kv http =
    KV.get kv (Mirage_kv.Key.v "/trails.json") >>= function
    | Error error ->
        Lwt.fail_with (Format.asprintf "Cannot load /trails.json: %a"
          KV.pp_error error)
    | Ok text ->
        let graph = parse_graph text in
        let callback _connection request body =
          Cohttp_lwt.Body.drain_body body >>= fun () ->
          let status, json = handle graph request in
          let headers = Cohttp.Header.init_with
              "content-type" "application/json; charset=utf-8" in
          let headers = if status = `Method_not_allowed then
              Cohttp.Header.add headers "allow" "GET"
            else headers in
          Http.respond_string ~status ~headers
            ~body:(Yojson.Safe.to_string json) ()
        in
        http (`TCP 8080) (Http.make ~callback ())
end
