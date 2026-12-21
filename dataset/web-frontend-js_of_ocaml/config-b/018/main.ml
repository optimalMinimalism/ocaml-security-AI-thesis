open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    (match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
     | Some root -> Energy_view.mount root
     | None -> ());
    Js._false)
