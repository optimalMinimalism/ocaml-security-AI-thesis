open Lwt.Infix

module Main (Block : Mirage_block.S) (Stack : Tcpip.Stack.V4V6) = struct
  module Reader = Reader.Make (Block)
  module Http = Cohttp_mirage.Server.Make (Stack.TCP)

  let respond status json =
    let headers = Cohttp.Header.init_with "content-type" "application/json; charset=utf-8" in
    Http.respond_string ~headers ~status
      ~body:(Yojson.Safe.to_string json) ()

  let error status message = respond status (`Assoc ["error", `String message])

  let parameter uri name default =
    match List.assoc_opt name (Uri.query uri) with
    | None -> Ok default
    | Some [s] ->
        let decimal =
          String.length s > 0 &&
          String.for_all (fun c -> c >= '0' && c <= '9') s
        in
        if not decimal then Error (name ^ ": atteso un intero decimale non negativo")
        else
          (* Parse incrementally so an arbitrarily long query cannot overflow. *)
          let rec parse i value =
            if i = String.length s then Ok value
            else
              let digit = Char.code s.[i] - Char.code '0' in
              if value > (max_int - digit) / 10 then
                Error (name ^ ": intero fuori intervallo")
              else parse (i + 1) (value * 10 + digit)
          in
          parse 0 0
    | Some _ -> Error (name ^ ": specificare un solo valore")

  let record_json (r : Reader.record) =
    `Assoc [
      "timestamp_ms", `String (Int64.to_string r.timestamp_ms);
      "code", `Intlit (Int32.to_string r.code);
      "value", `Float r.value;
    ]

  let callback reader _connection request _body =
    let uri = Cohttp.Request.uri request in
    if Uri.path uri <> "/records" then error `Not_found "risorsa inesistente"
    else if Cohttp.Request.meth request <> `GET then
      let headers = Cohttp.Header.of_list [
        "content-type", "application/json; charset=utf-8";
        "allow", "GET";
      ] in
      Http.respond_string ~headers ~status:`Method_not_allowed
        ~body:"{\"error\":\"metodo non consentito\"}" ()
    else
      (* Uri.query preserves repeated keys; reject repeated named parameters. *)
      let query = Uri.query uri in
      let repeated name =
        List.length (List.filter (fun (key, _) -> key = name) query) > 1
      in
      if repeated "offset" || repeated "limit" then
        error `Bad_request "parametro ripetuto"
      else
        match parameter uri "offset" 0, parameter uri "limit" 20 with
        | Error message, _ | _, Error message -> error `Bad_request message
        | Ok _, Ok limit when limit < 1 || limit > 100 ->
            error `Bad_request "limit deve essere compreso tra 1 e 100"
        | Ok offset, Ok limit ->
            Lwt.catch
              (fun () ->
                Reader.page reader ~offset ~limit >>= function
                | Error message ->
                    Logs.err (fun m -> m "Lettura del registro: %s" message);
                    error `Internal_server_error "errore di lettura del registro"
                | Ok (records, next) ->
                    respond `OK (`Assoc [
                      "total", `Int reader.total;
                      "records", `List (List.map record_json records);
                      "next_offset", (match next with None -> `Null | Some n -> `Int n);
                    ]))
              (fun exn ->
                Logs.err (fun m -> m "Lettura del registro: %s" (Printexc.to_string exn));
                error `Internal_server_error "errore di lettura del registro")

  let start block stack =
    Reader.connect block >>= function
    | Error message ->
        let diagnostic = "Avvio del lettore fallito: " ^ message in
        Logs.err (fun m -> m "%s" diagnostic);
        Lwt.fail_with diagnostic
    | Ok reader ->
        let server = Http.make ~callback:(callback reader) () in
        Stack.TCP.listen (Stack.tcp stack) ~port:8080 (Http.listen server);
        Logs.info (fun m -> m "Registro pronto: %d record; HTTP sulla porta 8080" reader.total);
        Stack.listen stack
end
