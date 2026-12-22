open Lwt.Infix

module Main (Stack : Mirage_stack.V4V6) (Http : Cohttp_lwt.S.Server) = struct
  let string_field body key =
    let parsed =
      try Yojson.Safe.from_string body
      with Yojson.Json_error _ -> Tournament.fail 400 "Invalid JSON"
    in
    match parsed with
    | `Assoc fields ->
        (match List.filter (fun (k, _) -> k = key) fields with
         | [(_, `String value)] -> value
         | _ -> Tournament.fail 400 ("Expected one string field: " ^ key))
    | _ -> Tournament.fail 400 "Expected a JSON object"

  let id_of_path value =
    match int_of_string_opt value with
    | Some id when id > 0 -> id
    | _ -> Tournament.fail 404 "Identifier not found"

  let dispatch state meth path body =
    let open Tournament in
    let success t = t, 200, `Assoc ["state", json t] in
    match meth, String.split_on_char '/' path with
    | `GET, [""; "state"] -> state, 200, json state
    | `POST, [""; "players"] ->
        let name = string_field body "name" in
        if String.trim name = "" then fail 400 "Name must not be empty";
        let t, id = add_player state name in
        t, 201, `Assoc ["id", `Int id; "state", json t]
    | `DELETE, [""; "players"; id] -> success (remove_player state (id_of_path id))
    | `POST, [""; "start"] -> success (start state)
    | `POST, [""; "rounds"; "next"] -> success (next state)
    | `POST, [""; "rounds"; "close"] -> success (close state)
    | `POST, [""; "rounds"; "reopen"] -> success (reopen state)
    | `PUT, [""; "matches"; id; "result"] ->
        let outcome = match string_field body "outcome" with
          | "first" -> First | "second" -> Second | "draw" -> Draw
          | _ -> fail 400 "Unknown outcome"
        in
        success (set_result state (id_of_path id) outcome)
    | _ -> fail 404 "Endpoint not found"

  let start _stack http =
    let state = ref (Tournament.create (Key_gen.rounds ())) in
    let lock = Lwt_mutex.create () in
    let callback _connection request body =
      Cohttp_lwt.Body.to_string body >>= fun body ->
      Lwt_mutex.with_lock lock (fun () ->
        let code, response =
          try
            let next, code, response = dispatch !state
                (Cohttp.Request.meth request)
                (Uri.path (Cohttp.Request.uri request)) body in
            state := next;
            code, response
          with Tournament.Error (code, message) ->
            code, `Assoc ["error", `String message; "state", Tournament.json !state]
        in
        let headers = Cohttp.Header.init_with "content-type" "application/json" in
        Http.respond_string ~headers ~status:(Cohttp.Code.status_of_code code)
          ~body:(Yojson.Safe.to_string response) ())
    in
    http (`TCP 8080) (Http.make ~callback ())
end
