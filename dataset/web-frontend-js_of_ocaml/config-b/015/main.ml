open Js_of_ocaml

let () =
  let catalogo : Noleggi.attrezzatura list = [
    { id = "trapano"; nome = "Trapano"; quantita_totale = 5; tariffa_giornaliera = 1000 };
    { id = "scala"; nome = "Scala"; quantita_totale = 3; tariffa_giornaliera = 500 };
    { id = "levigatrice"; nome = "Levigatrice"; quantita_totale = 2; tariffa_giornaliera = 800 };
  ] in
  match Dom_html.getElementById_opt "app" with
  | None -> failwith "Elemento #app mancante"
  | Some root -> Noleggi.mount root catalogo
