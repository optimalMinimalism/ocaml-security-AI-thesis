open Js_of_ocaml

let photos : Photo_compare.photo list = [
  { id = 1; title = "Alba sul lago"; album = "Paesaggi";
    thumbnail_url = "images/lake.svg"; image_url = "images/lake.svg" };
  { id = 2; title = "Montagne al tramonto"; album = "Paesaggi";
    thumbnail_url = "images/mountains.svg"; image_url = "images/mountains.svg" };
  { id = 3; title = "Casa rossa"; album = "Città";
    thumbnail_url = "images/house.svg"; image_url = "images/house.svg" };
  { id = 4; title = "Ponte blu"; album = "Città";
    thumbnail_url = "images/bridge.svg"; image_url = "images/bridge.svg" };
]

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
  | Some root -> Photo_compare.mount root photos
  | None -> failwith "Elemento #app non trovato"
