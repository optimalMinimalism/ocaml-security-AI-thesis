open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    (match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "editor")) with
     | None -> Firebug.console##error (Js.string "Elemento #editor non trovato")
     | Some container ->
         Mosaico.mount container
           [| "#ffffff"; "#222222"; "#e63946"; "#f4a261";
              "#e9c46a"; "#2a9d8f"; "#457b9d"; "#9b5de5" |]);
    Js._false)
