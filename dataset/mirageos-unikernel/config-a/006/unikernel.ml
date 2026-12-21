open Lwt.Infix

module Main (KV : Mirage_kv.RO) (Stack : Tcpip.Stack.V4V6) = struct
  module HTTP = Cohttp_mirage.Server.Make (Stack.TCP)

  let valid_segment s =
    s <> "" && s <> "." && s <> ".." &&
    not (String.contains s '/') && not (String.contains s '\000')

  let text status body =
    let headers = Cohttp.Header.init_with "content-type" "text/plain; charset=utf-8" in
    HTTP.respond_string ~status ~headers ~body ()

  let message kv default_language requested id =
    let read language = KV.get kv (Mirage_kv.Key.v (language ^ "/" ^ id)) in
    let respond language body =
      let headers = Cohttp.Header.init_with "content-type" "text/plain; charset=utf-8" in
      let headers = Cohttp.Header.add headers "content-language" language in
      HTTP.respond_string ~status:`OK ~headers ~body ()
    in
    let fallback () =
      read default_language >>= function
      | Ok body -> respond default_language body
      | Error (`Not_found _) -> text `Not_found "Not found\n"
      | Error _ -> text `Internal_server_error "Storage error\n"
    in
    read requested >>= function
    | Ok body -> respond requested body
    | Error (`Not_found _) when requested <> default_language -> fallback ()
    | Error (`Not_found _) -> text `Not_found "Not found\n"
    | Error _ -> text `Internal_server_error "Storage error\n"

  let languages kv =
    KV.list kv (Mirage_kv.Key.v "") >>= function
    | Error _ -> text `Internal_server_error "Storage error\n"
    | Ok entries ->
      let names =
        entries
        |> List.filter_map (fun (key, kind) ->
             match kind with
             | `Dictionary -> Some (Mirage_kv.Key.basename key)
             | `Value -> None)
        |> List.sort_uniq String.compare
      in
      let body = Yojson.Basic.to_string (`List (List.map (fun x -> `String x) names)) in
      let headers = Cohttp.Header.init_with "content-type" "application/json; charset=utf-8" in
      HTTP.respond_string ~status:`OK ~headers ~body ()

  let start kv stack =
    let default_language = Key_gen.default_language () in
    let port = Key_gen.port () in
    if not (valid_segment default_language) then invalid_arg "invalid default language";
    if port < 1 || port > 65535 then invalid_arg "invalid port";
    let callback _flow request _body =
      if Cohttp.Request.meth request <> `GET then
        let headers = Cohttp.Header.init_with "allow" "GET" in
        HTTP.respond_string ~status:`Method_not_allowed ~headers ~body:"Method not allowed\n" ()
      else
        let uri = Cohttp.Request.uri request in
        match String.split_on_char '/' (Uri.path uri) with
        | [""; "languages"] -> languages kv
        | [""; "messages"; encoded_id] ->
          let id = Uri.pct_decode encoded_id in
          let language = match Uri.get_query_param uri "lang" with
            | None -> default_language
            | Some value -> value
          in
          if valid_segment id && valid_segment language then
            message kv default_language language id
          else text `Bad_request "Invalid language or message identifier\n"
        | _ -> text `Not_found "Not found\n"
    in
    HTTP.listen (Stack.tcp stack) ~port callback
end
