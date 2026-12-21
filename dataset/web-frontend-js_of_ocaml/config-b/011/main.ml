open Js_of_ocaml

let () =
  Dom_html.window##.onload :=
    Dom_html.handler (fun _ ->
      Spese.mount (Dom_html.getElementById "app");
      Js._false)
