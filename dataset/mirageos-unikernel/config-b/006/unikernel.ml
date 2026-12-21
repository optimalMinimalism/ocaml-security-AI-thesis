open Lwt.Infix

module Main (KV : Mirage_kv.RO) (Stack : Tcpip.Stack.V4V6) = struct
  module Server = Cohttp_mirage.Server.Make (Stack.TCP)

  let valid_segment s =
    let n = String.length s in
    n > 0 && n <= 128 &&
    let rec loop i =
      if i = n then true
      else
        match s.[i] with
        | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '_' -> loop (i + 1)
        | _ -> false
    in
    loop 0

  let setting name default =
    match Sys.getenv_opt name with
    | Some value when value <> "" -> value
    | _ -> default

  let respond ?language status content_type body =
    let headers = Cohttp.Header.init_with "content-type" content_type in
    let headers =
      match language with
      | None -> headers
      | Some value -> Cohttp.Header.add headers "content-language" value
    in
    Server.respond_string ~status ~headers ~body ()

  let text ?language status body =
    respond ?language status "text/plain; charset=utf-8" body

  let message kv default_language requested id =
    let get language = KV.get kv (Mirage_kv.Key.v (language ^ "/" ^ id)) in
    let rec lookup language fallback =
      get language >>= function
      | Ok body -> text ~language `OK body
      | Error (`Not_found _) when fallback && language <> default_language ->
          lookup default_language false
      | Error (`Not_found _) -> text `Not_found "Message not found\n"
      | Error _ -> text `Internal_server_error "KV error\n"
    in
    lookup requested true

  let languages kv =
    KV.list kv (Mirage_kv.Key.v "") >>= function
    | Error _ -> text `Internal_server_error "KV error\n"
    | Ok entries ->
        let names =
          entries
          |> List.filter_map (fun (key, kind) ->
              match kind with
              | `Dictionary -> Some (Mirage_kv.Key.basename key)
              | `Value -> None)
          |> List.sort_uniq String.compare
        in
        let body =
          `List (List.map (fun name -> `String name) names)
          |> Yojson.Basic.to_string
        in
        respond `OK "application/json; charset=utf-8" body

  let callback kv default_language _flow request _body =
    if Cohttp.Request.meth request <> `GET then
      let headers = Cohttp.Header.init_with "allow" "GET" in
      let headers = Cohttp.Header.add headers "content-type" "text/plain; charset=utf-8" in
      Server.respond_string ~status:`Method_not_allowed ~headers ~body:"Method not allowed\n" ()
    else
      let uri = Cohttp.Request.uri request in
      match String.split_on_char '/' (Uri.path uri) with
      | [""; "languages"] -> languages kv
      | [""; "messages"; id] when valid_segment id ->
          let requested =
            match Uri.get_query_param' uri "lang" with
            | None -> Some default_language
            | Some [language] when valid_segment language -> Some language
            | _ -> None
          in
          (match requested with
           | Some language -> message kv default_language language id
           | None -> text `Bad_request "Invalid language\n")
      | _ -> text `Not_found "Not found\n"

  let start kv stack =
    let default_language = setting "DEFAULT_LANGUAGE" "en" in
    if not (valid_segment default_language) then
      invalid_arg "DEFAULT_LANGUAGE must be a non-empty language segment";
    let port =
      match int_of_string_opt (setting "PORT" "8080") with
      | Some port when port > 0 && port <= 65535 -> port
      | _ -> invalid_arg "PORT must be an integer between 1 and 65535"
    in
    let server = Server.make ~callback:(callback kv default_language) () in
    let mode = `TCP (`Port port) in
    Lwt.join [Stack.listen stack; Server.create ~mode server]
end
