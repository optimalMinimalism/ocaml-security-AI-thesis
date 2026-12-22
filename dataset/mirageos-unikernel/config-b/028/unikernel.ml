open Lwt.Infix

module Main
    (Stack : Mirage_stack.V4V6)
    (Store : Mirage_kv.RO)
    (Http : Cohttp_lwt.S.Server) = struct

  exception Bad_request of string

  let bad_request message = raise (Bad_request message)

  let parameter query name =
    match List.filter (fun (key, _) -> key = name) query with
    | [] -> None
    | [(_, [value])] -> Some value
    | [(_, [])] -> Some ""
    | _ -> bad_request ("Parametro ripetuto: " ^ name)

  let required query name =
    match parameter query name with
    | Some value when value <> "" -> value
    | _ -> bad_request ("Parametro mancante o vuoto: " ^ name)

  let json_response ?(extra_headers = []) status json =
    let headers =
      Cohttp.Header.of_list
        (("content-type", "application/json; charset=utf-8") :: extra_headers)
    in
    Http.respond_string ~status ~headers
      ~body:(Yojson.Safe.to_string json) ()

  let error ?extra_headers status reason =
    json_response ?extra_headers status (`Assoc ["reason", `String reason])

  let handle_route graph uri =
    try
      let query = Uri.query uri in
      let source = required query "from" in
      let target = required query "to" in
      let metric =
        match required query "metric" with
        | "meters" -> Routing.Meters
        | "minutes" -> Routing.Minutes
        | _ -> bad_request "Metric sconosciuta: usare meters oppure minutes"
      in
      let closed =
        match parameter query "closed" with
        | None -> Routing.String_set.empty
        | Some text ->
            String.split_on_char ',' text
            |> List.filter (fun value -> value <> "")
            |> List.fold_left
                 (fun set id -> Routing.String_set.add id set)
                 Routing.String_set.empty
      in
      match Routing.find graph ~source ~target ~metric ~closed with
      | Routing.Found route -> json_response `OK (Routing.route_json route)
      | Routing.Unknown_node -> error `Not_found "unknown_node"
      | Routing.Unreachable -> error `Not_found "unreachable"
    with
    | Bad_request message ->
        json_response `Bad_request
          (`Assoc ["reason", `String "bad_request"; "message", `String message])

  let callback graph _connection request body =
    Cohttp_lwt.Body.drain_body body >>= fun () ->
    let uri = Cohttp.Request.uri request in
    if Uri.path uri <> "/route" then error `Not_found "not_found"
    else
      match Cohttp.Request.meth request with
      | `GET -> handle_route graph uri
      | _ ->
          error ~extra_headers:["allow", "GET"]
            `Method_not_allowed "method_not_allowed"

  let start (_stack : Stack.t) store http =
    Store.get store (Mirage_kv.Key.v "/trails.json") >>= function
    | Error error ->
        Lwt.fail_with
          (Format.asprintf "Impossibile leggere /trails.json: %a" Store.pp_error error)
    | Ok document ->
        Lwt.catch
          (fun () ->
            let graph = Routing.of_string document in
            http (`TCP 8080) (Http.make ~callback:(callback graph) ()))
          (function
            | Routing.Invalid_graph message ->
                Lwt.fail_with ("Grafo non valido: " ^ message)
            | Yojson.Json_error message ->
                Lwt.fail_with ("JSON non valido in /trails.json: " ^ message)
            | error -> Lwt.fail error)
end
