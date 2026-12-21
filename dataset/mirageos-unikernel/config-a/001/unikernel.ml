open Lwt.Infix

let port =
  let open Cmdliner in
  let valid_port =
    Arg.conv
      ((fun value ->
          match int_of_string_opt value with
          | Some n when n >= 1 && n <= 65535 -> Ok n
          | _ -> Error (`Msg "port must be between 1 and 65535")),
       Format.pp_print_int)
  in
  Arg.(value & opt valid_port 8080 & info ["port"] ~doc:"HTTP listening port.")

let valid_segment value =
  String.length value > 0
  && value <> "."
  && value <> ".."
  && not (String.exists (function '/' | '\\' | '\000' -> true | _ -> false) value)

let valid_language value =
  let letter = function
    | 'a' .. 'z' | 'A' .. 'Z' -> true
    | _ -> false
  in
  String.length value > 0
  && letter value.[0]
  && List.for_all
       (fun part ->
         String.length part > 0
         && String.for_all
              (function 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' -> true | _ -> false)
              part)
       (String.split_on_char '-' value)

let default_language =
  let open Cmdliner in
  let language =
    Arg.conv
      ((fun value ->
          if valid_language value then Ok value
          else Error (`Msg "expected a language code such as it or en-US")),
       Format.pp_print_string)
  in
  Arg.(value & opt language "it"
       & info ["default-language"] ~doc:"Default and fallback language (case-sensitive KV directory name).")

module Main (KV : Mirage_kv.RO) (HTTP : Cohttp_lwt.S.Server) = struct
  let respond ?(extra = []) ~status ~content_type body =
    let headers =
      Cohttp.Header.of_list (("content-type", content_type) :: extra)
    in
    HTTP.respond_string ~headers ~status ~body ()

  let text ?extra status body =
    respond ?extra ~status ~content_type:"text/plain; charset=utf-8" body

  let storage_error error =
    Logs.err (fun log -> log "KV failure: %a" KV.pp_error error);
    text `Internal_server_error "Internal server error\n"

  let requested_language uri fallback =
    match List.filter (fun (name, _) -> name = "lang") (Uri.query uri) with
    | [] -> Ok fallback
    | [(_, [language])] when valid_language language -> Ok language
    | _ -> Error ()

  let read_message store ~default ~language id =
    let fetch language = KV.get store (Mirage_kv.Key.v (language ^ "/" ^ id)) in
    let success language body =
      text ~extra:["content-language", language] `OK body
    in
    fetch language >>= function
    | Ok body -> success language body
    | Error (`Not_found _) when language <> default ->
        fetch default >>= (function
          | Ok body -> success default body
          | Error (`Not_found _) -> text `Not_found "Message not found\n"
          | Error error -> storage_error error)
    | Error (`Not_found _) -> text `Not_found "Message not found\n"
    | Error error -> storage_error error

  let languages store =
    KV.list store Mirage_kv.Key.empty >>= function
    | Error error -> storage_error error
    | Ok entries ->
        let names =
          List.filter_map
            (fun (name, kind) ->
              match kind with
              | `Dictionary -> Some name
              | `Value -> None)
            entries
          |> List.sort_uniq String.compare
        in
        let body =
          Yojson.Safe.to_string (`List (List.map (fun name -> `String name) names))
        in
        respond ~status:`OK ~content_type:"application/json; charset=utf-8" body

  let callback store default _connection request body =
    Cohttp_lwt.Body.drain_body body >>= fun () ->
    if Cohttp.Request.meth request <> `GET then
      text ~extra:["allow", "GET"] `Method_not_allowed "Method not allowed\n"
    else
      let uri = Cohttp.Request.uri request in
      match String.split_on_char '/' (Uri.path uri) with
      | [""; "languages"] -> languages store
      | [""; "messages"; encoded_id] ->
          let id = Uri.pct_decode encoded_id in
          if not (valid_segment id) then
            text `Bad_request "Invalid message identifier\n"
          else
            (match requested_language uri default with
             | Error () -> text `Bad_request "Expected one valid lang parameter\n"
             | Ok language -> read_message store ~default ~language id)
      | _ -> text `Not_found "Route not found\n"

  let start store http port default =
    http (`TCP port) (HTTP.make ~callback:(callback store default) ())
end
