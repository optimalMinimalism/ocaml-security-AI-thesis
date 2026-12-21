open Js_of_ocaml

let () =
  let palette = [|
    "#ffffff"; "#e63946"; "#f4a261"; "#e9c46a";
    "#2a9d8f"; "#457b9d"; "#6a4c93"; "#222222"
  |] in
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "mosaico")) with
  | None -> Firebug.console##error (Js.string "Elemento #mosaico non trovato")
  | Some root -> Mosaico.mount root palette
