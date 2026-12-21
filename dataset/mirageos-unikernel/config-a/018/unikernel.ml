open Lwt.Infix

module Main (KV : Mirage_kv.RO) (Stack : Mirage_stack.V4V6) = struct
  module Server = Cohttp_mirage.Server.Make (Stack.TCP)
  module String_set = Set.Make (String)

  type edge = { id : string; src : string; dst : string; meters : int; minutes : int }
  type graph = { nodes : String_set.t; adjacency : (string, edge list) Hashtbl.t }
  type label = { weight : int; hops : int; ids : string list; nodes_rev : string list; edges_rev : edge list; meters : int; minutes : int }

  let field name = function
    | `Assoc fields -> (match List.assoc_opt name fields with Some v -> v | None -> failwith ("missing field: " ^ name))
    | _ -> failwith "expected JSON object"

  let string = function `String s -> s | _ -> failwith "expected string"
  let positive_int = function `Int n when n > 0 -> n | _ -> failwith "expected positive integer"
  let list = function `List xs -> xs | _ -> failwith "expected array"

  let parse_graph text =
    let json = Yojson.Basic.from_string text in
    let nodes_list = List.map string (list (field "nodes" json)) in
    let nodes = List.fold_left (fun s n -> if String_set.mem n s then failwith "duplicate node" else String_set.add n s) String_set.empty nodes_list in
    let adjacency = Hashtbl.create (max 1 (List.length nodes_list)) in
    List.iter (fun n -> Hashtbl.add adjacency n []) nodes_list;
    let ids = ref String_set.empty in
    let add n edge = Hashtbl.replace adjacency n (edge :: Hashtbl.find adjacency n) in
    List.iter (fun item ->
      let id = string (field "id" item) in
      let src = string (field "from" item) in
      let dst = string (field "to" item) in
      let meters = positive_int (field "meters" item) in
      let minutes = positive_int (field "minutes" item) in
      if String_set.mem id !ids then failwith "duplicate edge id";
      if not (String_set.mem src nodes && String_set.mem dst nodes) then failwith "edge refers to unknown node";
      ids := String_set.add id !ids;
      let edge = { id; src; dst; meters; minutes } in
      add src edge;
      if src <> dst then add dst edge
    ) (list (field "edges" json));
    { nodes; adjacency }

  let checked_add a b =
    if a > max_int - b then failwith "route total exceeds OCaml integer range" else a + b

  let compare_label a b =
    let c = Int.compare a.weight b.weight in
    if c <> 0 then c else
    let c = Int.compare a.hops b.hops in
    if c <> 0 then c else Stdlib.compare a.ids b.ids

  let route graph ~origin ~destination ~metric ~closed =
    let best = Hashtbl.create (String_set.cardinal graph.nodes) in
    let start = { weight = 0; hops = 0; ids = []; nodes_rev = [origin]; edges_rev = []; meters = 0; minutes = 0 } in
    Hashtbl.add best origin start;
    let rec search queue =
      match List.sort (fun (_, a) (_, b) -> compare_label a b) queue with
      | [] -> None
      | (node, current) :: rest ->
          if compare_label current (Hashtbl.find best node) <> 0 then search rest
          else if node = destination then Some current
          else
            let queue = List.fold_left (fun queue edge ->
              if String_set.mem edge.id closed then queue else
              let next = if edge.src = node then edge.dst else edge.src in
              let meters = checked_add current.meters edge.meters in
              let minutes = checked_add current.minutes edge.minutes in
              let candidate = {
                weight = (if metric = "meters" then meters else minutes);
                hops = current.hops + 1;
                ids = current.ids @ [edge.id];
                nodes_rev = next :: current.nodes_rev;
                edges_rev = edge :: current.edges_rev;
                meters; minutes;
              } in
              match Hashtbl.find_opt best next with
              | Some old when compare_label old candidate <= 0 -> queue
              | _ -> Hashtbl.replace best next candidate; (next, candidate) :: queue
            ) rest (Hashtbl.find graph.adjacency node) in
            search queue
    in
    search [origin, start]

  let json_response ~status json =
    let headers = Cohttp.Header.init_with "content-type" "application/json" in
    Server.respond_string ~status ~headers ~body:(Yojson.Basic.to_string json) ()

  let error status reason = json_response ~status (`Assoc ["reason", `String reason])

  let callback graph _flow request _body =
    let uri = Cohttp.Request.uri request in
    if Cohttp.Request.meth request <> `GET || Uri.path uri <> "/route" then
      error `Not_found "not_found"
    else
      let param key = match Uri.get_query_param uri key with Some s when s <> "" -> Some s | _ -> None in
      match param "from", param "to", param "metric" with
      | Some origin, Some destination, Some ("meters" | "minutes" as metric) ->
          if not (String_set.mem origin graph.nodes && String_set.mem destination graph.nodes) then
            error `Not_found "unknown_node"
          else
            let closed = match Uri.get_query_param uri "closed" with
              | None -> String_set.empty
              | Some value -> List.fold_left (fun set id -> String_set.add id set) String_set.empty (String.split_on_char ',' value)
            in
            (try match route graph ~origin ~destination ~metric ~closed with
             | None -> error `Not_found "unreachable"
             | Some result ->
                 json_response ~status:`OK (`Assoc [
                   "nodes", `List (List.map (fun x -> `String x) (List.rev result.nodes_rev));
                   "edges", `List (List.map (fun e -> `String e.id) (List.rev result.edges_rev));
                   "meters", `Int result.meters;
                   "minutes", `Int result.minutes;
                 ])
             with Failure _ -> error `Internal_server_error "total_overflow")
      | _ -> error `Bad_request "invalid_parameters"

  let start kv stack =
    KV.get kv (Mirage_kv.Key.v "trails.json") >>= function
    | Error e -> Lwt.fail_with (Format.asprintf "cannot read trails.json: %a" KV.pp_error e)
    | Ok contents ->
        let graph = parse_graph contents in
        let server = Server.make ~callback:(callback graph) () in
        Server.listen (Stack.tcp stack) ~port:8080 server;
        Stack.listen stack
end
