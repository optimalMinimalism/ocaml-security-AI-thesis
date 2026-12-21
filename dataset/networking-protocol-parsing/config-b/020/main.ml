open Fastcgi

let record kind id body =
  let n = String.length body in
  if n > 65535 then invalid_arg "record body too long";
  String.init 8 (function
    | 0 -> '\001' | 1 -> Char.chr kind
    | 2 -> Char.chr (id lsr 8) | 3 -> Char.chr (id land 255)
    | 4 -> Char.chr (n lsr 8) | 5 -> Char.chr (n land 255)
    | _ -> '\000') ^ body

let show_data d =
  let pairs = String.concat "; " (List.map (fun (k,v) -> Printf.sprintf "%S=%S" k v) d.params) in
  Printf.sprintf "id=%d keep_conn=%b params=[%s] stdin=%S" d.request_id d.keep_conn pairs d.stdin

let show_partial p =
  Printf.sprintf "%s params_remaining=%S params_ended=%b stdin_ended=%b"
    (show_data p.request) p.params_remaining p.params_ended p.stdin_ended

let show = function
  | Complete d -> Printf.printf "Complete %s\n" (show_data d)
  | Aborted p -> Printf.printf "Aborted %s\n" (show_partial p)
  | Incomplete p -> Printf.printf "Incomplete %s\n" (show_partial p)
  | Request_error e ->
    Printf.printf "Request_error id=%d reason=%S\n" e.request_id e.reason

let report (events, error) =
  List.iter show events;
  Option.iter (fun e -> Printf.printf "Connection_error offset=%Ld reason=%S\n" e.offset e.reason) error

let () =
  let begin_body = "\000\001\001\000\000\000\000\000" in
  let wire = String.concat "" [
    record 1 1 begin_body;
    record 1 2 begin_body;
    record 4 1 "\003\003fo";
    record 5 2 "partial";
    record 4 1 "obar!";
    record 4 1 "";
    record 5 1 "hello";
    record 5 1 "";
    record 2 2 "";
  ] in
  let decoder = create () in
  (* Split the physical byte stream independently of record boundaries. *)
  let rec send pos =
    if pos < String.length wire then begin
      let n = min 7 (String.length wire - pos) in
      report (feed decoder (String.sub wire pos n));
      send (pos + n)
    end
  in
  send 0;
  report (finish decoder)
