open Js_of_ocaml
open Museum_visit

let config = {
  rooms = [
    { id = "antica"; name = "Antichità"; theme = "Storia"; duration = 30; opens = 540; closes = 1020 };
    { id = "pittura"; name = "Pittura"; theme = "Arte"; duration = 25; opens = 570; closes = 1020 };
    { id = "scienza"; name = "Scienza"; theme = "Scienza"; duration = 35; opens = 600; closes = 1020 };
  ];
  sessions = [
    { id = "affreschi"; title = "Gli affreschi"; theme = "Arte"; room_id = "pittura"; starts = 600; duration = 30 };
    { id = "strumenti"; title = "Strumenti antichi"; theme = "Scienza"; room_id = "scienza"; starts = 660; duration = 25 };
  ];
  entry_position = "ingresso";
  transfers = [
    ("ingresso", "ingresso", 0); ("ingresso", "antica", 5); ("ingresso", "pittura", 10); ("ingresso", "scienza", 12);
    ("antica", "ingresso", 5); ("antica", "antica", 0); ("antica", "pittura", 5); ("antica", "scienza", 10);
    ("pittura", "ingresso", 10); ("pittura", "antica", 5); ("pittura", "pittura", 0); ("pittura", "scienza", 5);
    ("scienza", "ingresso", 12); ("scienza", "antica", 10); ("scienza", "pittura", 5); ("scienza", "scienza", 0);
  ];
  entry_time = 540;
  exit_time = 720;
}

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "museum")) with
  | None -> failwith "Elemento #museum non trovato"
  | Some root -> Museum_visit.mount root config
