open Js_of_ocaml
open Scaffale

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "scaffale")) with
  | None -> failwith "Elemento scaffale non trovato"
  | Some root ->
    mount root [
      { id = 1; titolo = "Il barone rampante"; autore = "Italo Calvino"; pagine_totali = 256; pagine_lette = 0 };
      { id = 2; titolo = "La coscienza di Zeno"; autore = "Italo Svevo"; pagine_totali = 400; pagine_lette = 120 };
      { id = 3; titolo = "Se questo è un uomo"; autore = "Primo Levi"; pagine_totali = 192; pagine_lette = 192 };
      { id = 4; titolo = "L'isola di Arturo"; autore = "Elsa Morante"; pagine_totali = 320; pagine_lette = 75 };
    ]
