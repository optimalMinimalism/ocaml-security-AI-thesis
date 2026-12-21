open Js_of_ocaml

let photos : Photo_compare.photo list = [
  { id = 1; title = "Alba sul mare"; album = "Mare";
    thumbnail_url = "images/alba.svg"; full_url = "images/alba.svg" };
  { id = 2; title = "Barca al tramonto"; album = "Mare";
    thumbnail_url = "images/barca.svg"; full_url = "images/barca.svg" };
  { id = 3; title = "Cime al mattino"; album = "Montagna";
    thumbnail_url = "images/cime.svg"; full_url = "images/cime.svg" };
  { id = 4; title = "Lago tra i monti"; album = "Montagna";
    thumbnail_url = "images/lago.svg"; full_url = "images/lago.svg" };
]

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    let root = Dom_html.getElementById "app" in
    Photo_compare.mount root photos;
    Js._false)
