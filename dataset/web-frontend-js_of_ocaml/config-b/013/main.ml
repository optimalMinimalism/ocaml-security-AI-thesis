open Js_of_ocaml

let libri : Scaffale.libro list = [
  { id = 1; titolo = "Il barone rampante"; autore = "Italo Calvino"; pagine_totali = 256; pagine_lette = 0 };
  { id = 2; titolo = "Orgoglio e pregiudizio"; autore = "Jane Austen"; pagine_totali = 432; pagine_lette = 120 };
  { id = 3; titolo = "Il piccolo principe"; autore = "Antoine de Saint-Exupéry"; pagine_totali = 96; pagine_lette = 96 };
  { id = 4; titolo = "Se questo è un uomo"; autore = "Primo Levi"; pagine_totali = 240; pagine_lette = 80 };
]

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "scaffale")) with
  | None -> failwith "Elemento #scaffale non trovato"
  | Some root -> Scaffale.mount root libri
