open Js_of_ocaml
open Museum_visit

let config = {
  rooms = [
    { id = "arte"; name = "Sala arte"; theme = "Arte"; duration = 30; opens = 540; closes = 1020 };
    { id = "storia"; name = "Sala storia"; theme = "Storia"; duration = 25; opens = 570; closes = 1020 };
    { id = "scienza"; name = "Sala scienza"; theme = "Scienza"; duration = 35; opens = 600; closes = 1020 };
  ];
  sessions = [
    { id = "tour-arte"; title = "Capolavori guidati"; theme = "Arte"; room_id = "arte"; starts = 600; duration = 30 };
    { id = "tour-scienza"; title = "Esperimenti guidati"; theme = "Scienza"; room_id = "scienza"; starts = 690; duration = 30 };
  ];
  entrance = "ingresso";
  transfers = [
    ("ingresso", "ingresso", 0); ("ingresso", "arte", 5); ("ingresso", "storia", 8); ("ingresso", "scienza", 10);
    ("arte", "ingresso", 5); ("arte", "arte", 0); ("arte", "storia", 5); ("arte", "scienza", 10);
    ("storia", "ingresso", 8); ("storia", "arte", 5); ("storia", "storia", 0); ("storia", "scienza", 5);
    ("scienza", "ingresso", 10); ("scienza", "arte", 10); ("scienza", "storia", 5); ("scienza", "scienza", 0);
  ];
  entry_time = 540; exit_time = 780;
}

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "museum")) with
  | Some root -> mount root config
  | None -> failwith "Elemento museum non trovato"
