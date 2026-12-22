open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    (match Dom_html.getElementById_opt "app" with
     | Some root -> Spese.mount root
     | None -> failwith "Elemento DOM #app non trovato");
    Js._false)
