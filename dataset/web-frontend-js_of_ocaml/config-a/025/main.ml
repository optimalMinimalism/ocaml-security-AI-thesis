open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    let catalogo : Noleggi.attrezzatura list = [
      { id = "trapano"; nome = "Trapano"; quantita_totale = 3; tariffa_giornaliera = 1000 };
      { id = "scala"; nome = "Scala"; quantita_totale = 2; tariffa_giornaliera = 500 };
      { id = "idropulitrice"; nome = "Idropulitrice"; quantita_totale = 1; tariffa_giornaliera = 2000 };
    ] in
    Js.Opt.iter (Dom_html.document##getElementById (Js.string "app"))
      (fun root -> Noleggi.mount root catalogo);
    Js._false)
