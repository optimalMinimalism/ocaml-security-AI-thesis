open Js_of_ocaml
open Flashcard_session

let cards = [
  { id = "f1"; category = "Fisiologia"; question = "Che cos'è la fotosintesi?"; answer = "Il processo con cui le piante usano la luce per produrre composti organici a partire da acqua e anidride carbonica." };
  { id = "f2"; category = "Fisiologia"; question = "Che cosa trasporta lo xilema?"; answer = "Acqua e sali minerali, principalmente dalle radici verso le altre parti della pianta." };
  { id = "f3"; category = "Fisiologia"; question = "Qual è la funzione degli stomi?"; answer = "Regolano gli scambi gassosi e la perdita di vapore acqueo." };
  { id = "m1"; category = "Morfologia"; question = "Che cos'è il picciolo?"; answer = "La parte che collega la lamina fogliare al fusto." };
  { id = "m2"; category = "Morfologia"; question = "Che cos'è il calice di un fiore?"; answer = "L'insieme dei sepali." };
  { id = "m3"; category = "Morfologia"; question = "Che cos'è una radice a fittone?"; answer = "Una radice con un asse principale sviluppato da cui si diramano radici laterali." };
]

let () =
  match Dom_html.getElementById_opt "app" with
  | Some root -> Flashcard_session.mount root cards
  | None -> failwith "Elemento #app non trovato"
