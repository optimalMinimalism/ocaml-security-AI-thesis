open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    let container = Dom_html.getElementById "segnapunti" in
    Segnapunti.mount container;
    Js._false)
