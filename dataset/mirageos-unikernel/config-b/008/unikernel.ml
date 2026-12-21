open Lwt.Infix

module Main (Block : Mirage_block.S) (Stack : Tcpip.Stack.V4V6) = struct
  module Reader = Reader.Make (Block)
  module Http = Cohttp_mirage.Server.Make (Stack)

  let json_headers = Cohttp.Header.init_with "content-type" "application/json"

  let respond status json =
    Http.respond_string ~status ~headers:json_headers ~body:(Yojson.Safe.to_string json) ()

  let error status message = respond status (`Assoc ["error", `String message])

  let decimal s =
    let n = String.length s in
    n > 0 &&
    let rec loop i =
      i = n || (s.[i] >= '0' && s.[i] <= '9' && loop (i + 1))
    in
    loop 0

  let parameter uri name default =
    match Uri.get_query_param' uri name with
    | None -> Some default
    | Some [s] when decimal s -> int_of_string_opt s
    | _ -> None

  let record_json (r : Reader.record) =
    `Assoc [
      "timestamp_ms", `String (Int64.to_string r.timestamp_ms);
      "code", `Intlit (Int32.to_string r.code);
      "value", `Float r.value;
    ]

  let callback reader _connection request _body =
    let uri = Cohttp.Request.uri request in
    if Cohttp.Request.meth request <> `GET || Uri.path uri <> "/records" then
      error `Not_found "not found"
    else
      match parameter uri "offset" 0, parameter uri "limit" 20 with
      | Some offset, Some limit when offset >= 0 && limit >= 1 && limit <= 100 ->
        Reader.page reader ~offset ~limit >>= (function
          | Error _ -> error `Internal_server_error "block read failed"
          | Ok records ->
            let total = Reader.total reader in
            let next = if offset >= total || List.length records >= total - offset then `Null
              else `Int (offset + List.length records) in
            respond `OK (`Assoc [
              "total", `Int total;
              "records", `List (List.map record_json records);
              "next_offset", next;
            ]))
      | _ -> error `Bad_request "offset must be non-negative and limit must be between 1 and 100"

  let start block stack =
    Reader.create block >>= function
    | Error message -> Lwt.fail_with ("invalid measurement image: " ^ message)
    | Ok reader ->
      let server = Http.make ~callback:(callback reader) () in
      Http.listen stack ~port:8080 server
end
