open Js_of_ocaml

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
  | Some root -> Spese.mount root
  | None -> Firebug.console##error (Js.string "Elemento #app non trovato")
