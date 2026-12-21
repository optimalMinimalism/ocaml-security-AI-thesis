open Websocket_decoder

let show = function
  | Message (Text, s) -> Printf.printf "Text: %S\n" s
  | Message (Binary, s) -> Printf.printf "Binary: %S\n" s
  | Ping s -> Printf.printf "Ping: %S\n" s
  | Pong s -> Printf.printf "Pong: %S\n" s
  | Close None -> print_endline "Close"
  | Close (Some (code, reason)) -> Printf.printf "Close %d: %S\n" code reason

let report (outcome : outcome) =
  List.iter show outcome.events;
  match outcome.error with
  | None -> ()
  | Some e -> Printf.printf "Error at %d: %s\n" e.offset e.message

let () =
  let decoder = create () in
  (* Non-final text "Hel", Ping "?", final continuation "lo". *)
  List.iter (fun chunk -> report (feed decoder chunk))
    ["\x01"; "\x03H"; "el\x89\x01"; "?\x80\x02l"; "o"];
  report (finish decoder);
  reset decoder;
  report (feed decoder "\x81\x02OK");
  report (finish decoder)
