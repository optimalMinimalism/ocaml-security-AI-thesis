open Websocket_decoder

let kind_name = function Text -> "Text" | Binary -> "Binary"

let error_name = function
  | Reserved_bits -> "Reserved_bits"
  | Unsupported_opcode n -> Printf.sprintf "Unsupported_opcode(%d)" n
  | Fragmented_control -> "Fragmented_control"
  | Control_payload_too_large -> "Control_payload_too_large"
  | Unexpected_continuation -> "Unexpected_continuation"
  | Message_already_open -> "Message_already_open"
  | Invalid_64_bit_length -> "Invalid_64_bit_length"
  | Nonminimal_length -> "Nonminimal_length"
  | Length_not_representable -> "Length_not_representable"
  | Message_too_large -> "Message_too_large"
  | Invalid_close_payload -> "Invalid_close_payload"
  | Incomplete_frame -> "Incomplete_frame"
  | Unfinished_message -> "Unfinished_message"

let show (result : outcome) =
  List.iter (function
    | Message (kind, text) ->
        Printf.printf "Message %s %S\n" (kind_name kind) text
    | Ping data -> Printf.printf "Ping %S\n" data
    | Pong data -> Printf.printf "Pong %S\n" data
    | Close { code; reason } ->
        let code = match code with None -> "nessuno" | Some n -> string_of_int n in
        Printf.printf "Close codice=%s motivo=%S\n" code reason
  ) result.events;
  Option.iter (fun (error : error) ->
    Printf.printf "Errore a offset %d: %s\n"
      error.offset (error_name error.kind)
  ) result.error

let show_state decoder =
  let s = state decoder in
  let status = match s.status with
    | Open -> "Open"
    | Closed -> "Closed"
    | Finished -> "Finished"
    | Failed _ -> "Failed"
  in
  Printf.printf "Stato %s, offset=%d, frame=%b, messaggio=%b\n"
    status s.offset s.frame_in_progress s.message_in_progress

let () =
  let decoder = create () in
  (* Text non finale: "Ciao "; Ping: "?"; continuazione finale: "mondo".
     I blocchi separano anche le intestazioni e i payload. *)
  List.iter (fun block -> show (feed decoder block)) [
    "\x01";
    "\x05Ci";
    "ao \x89";
    "\x01?\x80\x05mo";
    "ndo";
  ];
  show (finish decoder);
  show_state decoder;
  reset decoder;
  (* Text mascherato "OK": maschera 01 02 03 04, payload 4e 49. *)
  show (feed decoder "\x81\x82\x01");
  show (feed decoder "\x02\x03\x04\x4e\x49");
  (* Close 1000 con motivo "ok". *)
  show (feed decoder "\x88\x04\x03\xe8ok");
  show_state decoder;
  show (finish decoder)
