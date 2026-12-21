open Js_of_ocaml

let photos : Photo_compare.photo list = [
  { id = 1; title = "Alba sulle montagne"; album = "Natura";
    thumbnail_url = "assets/montagne.svg"; full_url = "assets/montagne.svg" };
  { id = 2; title = "Lago tranquillo"; album = "Natura";
    thumbnail_url = "assets/lago.svg"; full_url = "assets/lago.svg" };
  { id = 3; title = "Piazza al tramonto"; album = "Città";
    thumbnail_url = "assets/piazza.svg"; full_url = "assets/piazza.svg" };
  { id = 4; title = "Palazzi colorati"; album = "Città";
    thumbnail_url = "assets/palazzi.svg"; full_url = "assets/palazzi.svg" };
]

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
  | Some root -> Photo_compare.mount root photos
  | None -> failwith "Contenitore #app non trovato"
