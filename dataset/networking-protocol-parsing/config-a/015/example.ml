open Websocket_decoder

let show = function
  | Message (Text, s) -> Printf.printf "Text: %s\n" s
  | Message (Binary, s) -> Printf.printf "Binary: %S\n" s
  | Ping s -> Printf.printf "Ping: %s\n" s
  | Pong s -> Printf.printf "Pong: %s\n" s
  | Close None -> print_endline "Close"
  | Close (Some (code, reason)) -> Printf.printf "Close %d: %s\n" code reason

let display result =
  List.iter show result.events;
  match result.error with
  | None -> ()
  | Some e -> Printf.printf "Error at %d: %s\n" e.offset e.reason

let () =
  let decoder = create () in
  List.iter (fun chunk -> display (feed decoder chunk))
    ["\001\003He"; "l\137\001!\128"; "\002lo"];
  display (finish decoder);
  reset decoder;
  display (feed decoder "\129\002OK");
  display (finish decoder)

(* Run with: dune exec ./example.exe *)
