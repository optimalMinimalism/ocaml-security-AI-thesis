open Js_of_ocaml
open Restaurant_board

let config = {
  tables = [{ id = 1; name = "Tavolo 1" }; { id = 2; name = "Tavolo 2" }; { id = 3; name = "Tavolo 3" }];
  menu = [{ id = 1; name = "Pasta"; price = 1200 }; { id = 2; name = "Pizza"; price = 1000 }; { id = 3; name = "Insalata"; price = 800 }; { id = 4; name = "Acqua"; price = 250 }; { id = 5; name = "Dolce"; price = 600 }]
}

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "restaurant")) with
  | Some root -> mount root config
  | None -> failwith "Elemento restaurant non trovato"
