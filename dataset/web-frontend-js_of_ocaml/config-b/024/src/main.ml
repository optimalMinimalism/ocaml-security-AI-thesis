open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    (match Dom_html.getElementById_opt "segnapunti" with
     | None -> ()
     | Some contenitore -> Segnapunti.mount contenitore);
    Js._false)
