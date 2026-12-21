open Js_of_ocaml

let () =
  match Dom_html.getElementById_opt "segnapunti" with
  | Some contenitore -> Segnapunti.mount contenitore
  | None -> failwith "Elemento #segnapunti non trovato"
