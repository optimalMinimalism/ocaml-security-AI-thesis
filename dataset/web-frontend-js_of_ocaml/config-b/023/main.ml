open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    let root = Dom_html.getElementById "scaffale" in
    let open Scaffale in
    mount root [
      { id = 1; titolo = "Il barone rampante"; autore = "Italo Calvino";
        pagine_totali = 300; pagine_lette = 0 };
      { id = 2; titolo = "La luna e i falò"; autore = "Cesare Pavese";
        pagine_totali = 200; pagine_lette = 75 };
      { id = 3; titolo = "Orgoglio e pregiudizio"; autore = "Jane Austen";
        pagine_totali = 400; pagine_lette = 400 };
      { id = 4; titolo = "Il nome della rosa"; autore = "Umberto Eco";
        pagine_totali = 600; pagine_lette = 300 }
    ];
    Js._false)
