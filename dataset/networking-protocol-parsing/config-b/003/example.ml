let print_item = function
  | Smtp_replies.Reply reply ->
      Printf.printf "Risposta %d\n" reply.code;
      List.iter (fun text -> Printf.printf "  %S\n" text) reply.texts
  | Smtp_replies.Error error ->
      Printf.eprintf "Errore di parsing all'offset %d\n" error.offset

let () =
  let parser = Smtp_replies.create () in
  let fragments = [
    "25";
    "0-prima riga\r";
    "\n250-seconda riga\r\n250 ";
    "ultima riga\r\n221 Arrive";
    "derci\r\n";
  ] in
  List.iter
    (fun fragment -> List.iter print_item (Smtp_replies.feed parser fragment))
    fragments;
  List.iter print_item (Smtp_replies.finish parser)
