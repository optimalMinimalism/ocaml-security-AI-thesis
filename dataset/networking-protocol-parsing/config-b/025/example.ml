open Websocket_decoder

let show_event = function
  | Message (kind, payload) ->
      Printf.printf "Message %s %S\n"
        (match kind with Text -> "Text" | Binary -> "Binary") payload
  | Ping payload -> Printf.printf "Ping %S\n" payload
  | Pong payload -> Printf.printf "Pong %S\n" payload
  | Close { code; reason } ->
      Printf.printf "Close code=%s reason=%S\n"
        (match code with None -> "none" | Some n -> string_of_int n) reason

let show_outcome result =
  List.iter show_event result.events;
  match result.error with
  | None -> ()
  | Some e -> Printf.printf "Errore all'offset %Ld\n" e.offset

let show_state decoder =
  let s = state decoder in
  let label = match s.status with
    | Running -> "Running"
    | Closed -> "Closed"
    | Finished -> "Finished"
    | Failed _ -> "Failed"
  in
  Printf.printf "Stato %s, offset=%Ld\n" label s.offset

let () =
  let decoder = create () in
  (* Text non finale "Hel", Ping "?", continuazione finale "lo".
     Il Ping è mascherato con la chiave 01 02 03 04: '?' xor 01 = 3e.
     I blocchi interrompono intestazioni, maschera e payload. *)
  let chunks = [
    "\001";
    "\003H";
    "el\137\129\001";
    "\002\003";
    "\004\062\128";
    "\002l";
    "o";
  ] in
  List.iter (fun chunk -> show_outcome (feed decoder chunk)) chunks;
  show_outcome (finish decoder);
  show_state decoder;
  reset decoder;
  show_state decoder;
  show_outcome (feed decoder "\130\002OK");
  (* Close 1000, seguito da byte ignorati. *)
  show_outcome (feed decoder "\136\002\003\232ignorati");
  show_state decoder;
  show_outcome (finish decoder)
