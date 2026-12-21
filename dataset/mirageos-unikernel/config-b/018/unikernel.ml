open Lwt.Infix

module Main (Stack : Mirage_stack.V4V6) (KV : Mirage_kv.RO) = struct
  module Server = Cohttp_mirage.Server.Make (Stack.TCP)
  module String_set = Set.Make (String)
  module String_map = Map.Make (String)

  type edge = {
    id : string;
    source : string;
    target : string;
    meters : int;
    minutes : int;
  }

  type graph = {
    nodes : String_set.t;
    adjacency : (string * edge) list String_map.t;
  }

  type metric = Meters | Minutes

  type path = {
    node : string;
    weight : int;
    hops : int;
    ids : string list;
    nodes_rev : string list;
    meters_total : int;
    minutes_total : int;
  }

  let invalid message = invalid_arg ("trails.json: " ^ message)

  let object_fields = function
    | `Assoc fields -> fields
    | _ -> invalid "expected an object"

  let field name fields =
    match List.assoc_opt name fields with
    | Some value -> value
    | None -> invalid ("missing field " ^ name)

  let string = function
    | `String value when value <> "" -> value
    | _ -> invalid "expected a nonempty string"

  let positive_int = function
    | `Int value when value > 0 -> value
    | _ -> invalid "expected a positive integer"

  let array = function
    | `List values -> values
    | _ -> invalid "expected an array"

  let checked_add a b =
    if b > max_int - a then invalid "path total exceeds OCaml integer range";
    a + b

  let load_graph text =
    let fields = object_fields (Yojson.Basic.from_string text) in
    let nodes =
      List.fold_left (fun set value ->
        let name = string value in
        if String_set.mem name set then invalid "duplicate node";
        String_set.add name set
      ) String_set.empty (array (field "nodes" fields))
    in
    let add_arc from_ to_ edge adjacency =
      let previous = match String_map.find_opt from_ adjacency with
        | Some arcs -> arcs
        | None -> []
      in
      String_map.add from_ ((to_, edge) :: previous) adjacency
    in
    let _, adjacency =
      List.fold_left (fun (ids, adjacency) value ->
        let fields = object_fields value in
        let edge = {
          id = string (field "id" fields);
          source = string (field "from" fields);
          target = string (field "to" fields);
          meters = positive_int (field "meters" fields);
          minutes = positive_int (field "minutes" fields);
        } in
        if String_set.mem edge.id ids then invalid "duplicate edge id";
        if not (String_set.mem edge.source nodes && String_set.mem edge.target nodes)
        then invalid "edge references an unknown node";
        let adjacency = add_arc edge.source edge.target edge adjacency in
        let adjacency = add_arc edge.target edge.source edge adjacency in
        String_set.add edge.id ids, adjacency
      ) (String_set.empty, String_map.empty) (array (field "edges" fields))
    in
    { nodes; adjacency }

  let compare_path a b =
    let c = Int.compare a.weight b.weight in
    if c <> 0 then c else
    let c = Int.compare a.hops b.hops in
    if c <> 0 then c else
    Stdlib.compare a.ids b.ids

  let rec insert path = function
    | [] -> [path]
    | head :: tail as queue ->
      if compare_path path head <= 0 then path :: queue
      else head :: insert path tail

  let route graph ~source ~target ~metric ~closed =
    let initial = {
      node = source; weight = 0; hops = 0; ids = [];
      nodes_rev = [source]; meters_total = 0; minutes_total = 0;
    } in
    let rec search queue best =
      match queue with
      | [] -> None
      | current :: rest ->
        begin match String_map.find_opt current.node best with
        | Some known when compare_path current known > 0 -> search rest best
        | _ when current.node = target -> Some current
        | _ ->
          let arcs = match String_map.find_opt current.node graph.adjacency with
            | Some arcs -> arcs
            | None -> []
          in
          let queue, best = List.fold_left (fun (queue, best) (next, edge) ->
            if String_set.mem edge.id closed then queue, best
            else
              let meters_total = checked_add current.meters_total edge.meters in
              let minutes_total = checked_add current.minutes_total edge.minutes in
              let weight = match metric with Meters -> meters_total | Minutes -> minutes_total in
              let candidate = {
                node = next; weight; hops = current.hops + 1;
                ids = current.ids @ [edge.id];
                nodes_rev = next :: current.nodes_rev;
                meters_total; minutes_total;
              } in
              match String_map.find_opt next best with
              | Some previous when compare_path candidate previous >= 0 -> queue, best
              | _ -> insert candidate queue, String_map.add next candidate best
          ) (rest, best) arcs in
          search queue best
        end
    in
    search [initial] (String_map.singleton source initial)

  let json_response status json =
    let headers = Cohttp.Header.init_with "content-type" "application/json; charset=utf-8" in
    Server.respond_string ~status ~headers ~body:(Yojson.Basic.to_string json) ()

  let error status reason = json_response status (`Assoc ["reason", `String reason])

  let callback graph _flow request _body =
    let uri = Cohttp.Request.uri request in
    if Cohttp.Request.meth request <> `GET || Uri.path uri <> "/route" then
      error `Not_found "not_found"
    else
      let single name =
        match Uri.get_query_param' uri name with
        | Some [value] when value <> "" -> Some value
        | _ -> None
      in
      match single "from", single "to", single "metric" with
      | Some source, Some target, Some metric_name ->
        let metric = match metric_name with
          | "meters" -> Some Meters
          | "minutes" -> Some Minutes
          | _ -> None
        in
        begin match metric with
        | None -> error `Bad_request "invalid_metric"
        | Some metric ->
          if not (String_set.mem source graph.nodes && String_set.mem target graph.nodes) then
            error `Not_found "unknown_node"
          else
            let closed =
              match Uri.get_query_param' uri "closed" with
              | None -> String_set.empty
              | Some values ->
                List.fold_left (fun set value ->
                  List.fold_left (fun set id ->
                    if id = "" then set else String_set.add id set
                  ) set (String.split_on_char ',' value)
                ) String_set.empty values
            in
            begin match route graph ~source ~target ~metric ~closed with
            | None -> error `Not_found "unreachable"
            | Some path ->
              let strings xs = `List (List.map (fun x -> `String x) xs) in
              json_response `OK (`Assoc [
                "nodes", strings (List.rev path.nodes_rev);
                "edges", strings path.ids;
                "meters", `Int path.meters_total;
                "minutes", `Int path.minutes_total;
              ])
            end
        end
      | _ -> error `Bad_request "missing_or_invalid_parameter"

  let start stack kv =
    KV.get kv (Mirage_kv.Key.v "trails.json") >>= function
    | Error error ->
      Lwt.fail_with (Format.asprintf "Cannot read /trails.json: %a" KV.pp_error error)
    | Ok text ->
      let graph = load_graph text in
      let server = Server.make ~callback:(callback graph) () in
      Server.listen (Stack.tcp stack) ~port:8080 server
end
