open Lwt.Infix

module Main (B : Mirage_block.S) (Http : Cohttp_lwt.S.Server) = struct
  module Reader = Record_reader.Make (B)

  (* Accept only nonempty ASCII decimal numbers; check overflow before every
     multiplication. Signs, whitespace, fractions and exponents are rejected. *)
  let decimal ~maximum text =
    let length = String.length text in
    let rec loop index value =
      if index = length then Ok value
      else
        let c = text.[index] in
        if c < '0' || c > '9' then Error "expected unsigned decimal integer"
        else
          let digit = Char.code c - Char.code '0' in
          if value > maximum / 10 ||
             (value = maximum / 10 && digit > maximum mod 10)
          then Error "integer exceeds permitted maximum"
          else loop (index + 1) (value * 10 + digit)
    in
    if length = 0 then Error "empty integer" else loop 0 0

  let parameters uri =
    let query = Uri.query uri in
    let rec collect offset limit = function
      | [] ->
          Ok ((match offset with None -> 0 | Some n -> n),
              (match limit with None -> 20 | Some n -> n))
      | ("offset", [ value ]) :: rest when offset = None ->
          (match decimal ~maximum:max_int value with
           | Error error -> Error ("offset: " ^ error)
           | Ok n -> collect (Some n) limit rest)
      | ("limit", [ value ]) :: rest when limit = None ->
          (match decimal ~maximum:100 value with
           | Error error -> Error ("limit: " ^ error)
           | Ok 0 -> Error "limit must be between 1 and 100"
           | Ok n -> collect offset (Some n) rest)
      | (name, _) :: _ ->
          Error ("unknown, duplicate or missing query parameter: " ^ name)
    in
    collect None None query

  let respond ?(extra = []) status json =
    let headers = Cohttp.Header.of_list
      (("content-type", "application/json; charset=utf-8") ::
       ("cache-control", "no-store") :: extra)
    in
    Http.respond_string ~status ~headers ~body:(Yojson.Safe.to_string json) ()

  let error status message = respond status (`Assoc [ "error", `String message ])

  let callback reader _connection request body =
    Lwt.catch
      (fun () ->
        Cohttp_lwt.Body.drain_body body >>= fun () ->
        let uri = Cohttp.Request.uri request in
        if Uri.path uri <> "/records" then error `Not_found "not found"
        else if Cohttp.Request.meth request <> `GET then
          respond ~extra:[ "allow", "GET" ] `Method_not_allowed
            (`Assoc [ "error", `String "GET required" ])
        else
          match parameters uri with
          | Error message -> error `Bad_request message
          | Ok (offset, limit) ->
              Reader.page reader ~offset ~limit >>= function
              | Ok page -> respond `OK (Reader.page_to_json page)
              | Error message ->
                  Printf.eprintf "records read failed: %s\n%!" message;
                  error `Internal_server_error "cannot read records")
      (fun exn ->
        Printf.eprintf "HTTP handler failed: %s\n%!" (Printexc.to_string exn);
        error `Internal_server_error "internal server error")

  let start block http =
    Reader.connect block >>= function
    | Error message ->
        let diagnostic = "measurement registry startup failed: " ^ message in
        Printf.eprintf "%s\n%!" diagnostic;
        Lwt.fail_with diagnostic
    | Ok reader ->
        Printf.printf "Measurement registry listening on TCP 8080\n%!";
        http (`TCP 8080) (Http.make ~callback:(callback reader) ())
end
