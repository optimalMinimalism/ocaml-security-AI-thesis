open Js_of_ocaml

let libri : Scaffale.libro list = [
  { id = 1; titolo = "Il barone rampante"; autore = "Italo Calvino";
    pagine_totali = 300; pagine_lette = 0 };
  { id = 2; titolo = "La luna e i falò"; autore = "Cesare Pavese";
    pagine_totali = 200; pagine_lette = 80 };
  { id = 3; titolo = "Orgoglio e pregiudizio"; autore = "Jane Austen";
    pagine_totali = 400; pagine_lette = 400 };
  { id = 4; titolo = "Una stanza tutta per sé"; autore = "Virginia Woolf";
    pagine_totali = 160; pagine_lette = 120 };
]

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    let contenitore = Dom_html.getElementById "app" in
    Scaffale.mount contenitore libri;
    Js._false)
