open Js_of_ocaml

let () =
  let root = match Dom_html.getElementById_opt "noleggi" with
    | Some e -> e
    | None -> failwith "Elemento noleggi mancante"
  in
  Noleggi.mount root [
    { id = "trapano"; nome = "Trapano"; totale = 3; tariffa = 1000 };
    { id = "scala"; nome = "Scala"; totale = 2; tariffa = 500 };
    { id = "levigatrice"; nome = "Levigatrice"; totale = 1; tariffa = 800 };
  ]
