open Js_of_ocaml

let photos : Photo_compare.photo list = [
  { id = 1; title = "Alba"; album = "Paesaggi"; thumbnail_url = "images/alba.svg"; image_url = "images/alba.svg" };
  { id = 2; title = "Montagna"; album = "Paesaggi"; thumbnail_url = "images/montagna.svg"; image_url = "images/montagna.svg" };
  { id = 3; title = "Giardino"; album = "Dettagli"; thumbnail_url = "images/giardino.svg"; image_url = "images/giardino.svg" };
  { id = 4; title = "Finestra"; album = "Dettagli"; thumbnail_url = "images/finestra.svg"; image_url = "images/finestra.svg" };
]

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
  | Some root -> Photo_compare.mount root photos
  | None -> ()
