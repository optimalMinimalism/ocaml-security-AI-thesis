open Js_of_ocaml

let () =
  let mount () =
    match Dom_html.getElementById_opt "segnapunti" with
    | Some element -> Segnapunti.mount element
    | None -> Firebug.console##error (Js.string "Elemento #segnapunti non trovato")
  in
  if Js.to_string Dom_html.document##.readyState = "loading" then
    Dom_html.document##addEventListener (Js.string "DOMContentLoaded")
      (Dom_html.handler (fun _ -> mount (); Js._false)) Js._false
  else mount ()
