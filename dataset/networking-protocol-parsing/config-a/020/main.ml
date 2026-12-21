open Fastcgi

let record kind id body =
  let n = String.length body in
  if n > 65535 then invalid_arg "record body too large";
  String.init 8 (function
    | 0 -> Char.chr 1 | 1 -> Char.chr kind
    | 2 -> Char.chr (id lsr 8) | 3 -> Char.chr (id land 255)
    | 4 -> Char.chr (n lsr 8) | 5 -> Char.chr (n land 255)
    | _ -> '\000') ^ body

let begin_body = "\000\001\001\000\000\000\000\000"

let show_request label r =
  Printf.printf "%s id=%d keep_conn=%b params=[%s] stdin=%S\n"
    label r.request_id r.keep_conn
    (String.concat "; " (List.map (fun (k,v) -> Printf.sprintf "%S=%S" k v) r.params))
    r.stdin

let show_event = function
  | Complete r -> show_request "Complete" r
  | Aborted p ->
    show_request "Aborted" p.request;
    Printf.printf "  params_remainder=%S params_terminated=%b stdin_terminated=%b\n"
      p.params_remainder p.params_terminated p.stdin_terminated
  | Incomplete p -> show_request "Incomplete" p.request
  | Request_error (id, message, _) -> Printf.printf "Request_error id=%d: %s\n" id message

let show_error = function
  | None -> ()
  | Some (Invalid_version {offset; version}) ->
    Printf.printf "Invalid_version offset=%d version=%d\n" offset version
  | Some (Truncated_record {offset}) -> Printf.printf "Truncated_record offset=%d\n" offset

let () =
  let wire = String.concat "" [
    record 1 1 begin_body; record 1 2 begin_body;
    record 4 1 "\003\003fo"; record 5 2 "partial";
    record 4 1 "obar"; record 4 1 "";
    record 5 1 "hello"; record 5 1 "";
    record 2 2 "";
  ] in
  let decoder = create () in
  (* Feed fragments that split headers and PARAMS contents. *)
  let rec send pos =
    if pos < String.length wire then begin
      let n = min 7 (String.length wire - pos) in
      let events, error = feed decoder (String.sub wire pos n) in
      List.iter show_event events; show_error error;
      send (pos + n)
    end
  in
  send 0;
  let events, error = finish decoder in
  List.iter show_event events; show_error error
