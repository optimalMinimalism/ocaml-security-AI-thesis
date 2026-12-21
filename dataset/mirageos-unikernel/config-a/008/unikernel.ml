open Lwt.Infix

module Main (Block : Mirage_block.S) (Http : Cohttp_lwt.S.Server) = struct
  module Reader = Reader.Make (Block)

  let respond status body =
    let headers = Cohttp.Header.init_with "content-type" "application/json" in
    Http.respond_string ~status ~headers ~body ()

  let error status message =
    respond status (Yojson.Safe.to_string (`Assoc [ "error", `String message ]))

  let decimal s =
    let n = String.length s in
    n > 0 &&
    let rec loop i =
      i = n || (s.[i] >= '0' && s.[i] <= '9' && loop (i + 1))
    in
    loop 0

  let parameter uri name default =
    match Uri.get_query_param' uri name with
    | None -> Ok default
    | Some [ value ] when decimal value ->
        (match int_of_string_opt value with
         | Some n when n >= 0 -> Ok n
         | _ -> Error ("invalid " ^ name))
    | Some _ -> Error ("invalid " ^ name)

  let record_json (r : Reader.record) =
    `Assoc [
      "timestamp_ms", `String (Int64.to_string r.timestamp_ms);
      "code", `Intlit (Int32.to_string r.code);
      "value", `Float r.value;
    ]

  let callback reader _connection request _body =
    let uri = Cohttp.Request.uri request in
    if Cohttp.Request.meth request <> `GET then
      error `Method_not_allowed "method not allowed"
    else if Uri.path uri <> "/records" then
      error `Not_found "not found"
    else
      match parameter uri "offset" 0, parameter uri "limit" 20 with
      | Error e, _ | _, Error e -> error `Bad_request e
      | Ok _, Ok limit when limit < 1 || limit > 100 ->
          error `Bad_request "limit must be between 1 and 100"
      | Ok offset, Ok limit ->
          Reader.page reader ~offset ~limit >>= function
          | Error e -> error `Internal_server_error e
          | Ok records ->
              let total = Reader.total reader in
              let next =
                if offset >= total then `Null
                else
                  let end_offset = offset + List.length records in
                  if end_offset >= total then `Null else `Int end_offset
              in
              let body =
                `Assoc [
                  "total", `Int total;
                  "records", `List (List.map record_json records);
                  "next_offset", next;
                ]
              in
              respond `OK (Yojson.Safe.to_string body)

  let start block http =
    Reader.open_device block >>= function
    | Error e -> Lwt.fail_with ("measurement image: " ^ e)
    | Ok reader ->
        let server = Http.make ~callback:(callback reader) () in
        Http.listen http server
end
