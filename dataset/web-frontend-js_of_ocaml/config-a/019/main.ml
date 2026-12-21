open Js_of_ocaml

let cards : Flashcard_session.card list = [
  { id = "f1"; category = "Fiori"; question = "Quale parte del fiore produce il polline?"; answer = "L'antera." };
  { id = "f2"; category = "Fiori"; question = "Come si chiama l'insieme dei petali?"; answer = "Corolla." };
  { id = "f3"; category = "Fiori"; question = "Quale struttura riceve il polline?"; answer = "Lo stigma." };
  { id = "r1"; category = "Radici"; question = "Qual è la funzione principale delle radici?"; answer = "Assorbire acqua e sali minerali e ancorare la pianta." };
  { id = "r2"; category = "Radici"; question = "Come si chiama la radice principale molto sviluppata?"; answer = "Fittone." };
  { id = "r3"; category = "Radici"; question = "Quali strutture aumentano la superficie di assorbimento della radice?"; answer = "I peli radicali." };
]

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
  | Some root -> Flashcard_session.mount root cards
  | None -> Firebug.console##error (Js.string "Elemento #app non trovato")
