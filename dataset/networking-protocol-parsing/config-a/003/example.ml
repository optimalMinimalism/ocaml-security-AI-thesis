open Smtp_replies

let print_item = function
  | Reply reply ->
      Printf.printf "Risposta %d\n" reply.code;
      List.iter (fun text -> Printf.printf "  %S\n" text) reply.texts
  | Error error ->
      Printf.eprintf "Errore di parsing al byte %d\n" error.offset

let () =
  let parser = create () in
  let fragments = [
    "25";
    "0-mail.example\r";
    "\n250-PIPELINING\r\n250 ";
    "OK\r\n221 Bye\r\n";
  ] in
  List.iter
    (fun fragment -> List.iter print_item (feed parser fragment))
    fragments;
  List.iter print_item (finish parser)
