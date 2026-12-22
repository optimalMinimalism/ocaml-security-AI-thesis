open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "spese")) with
    | None -> Js._false
    | Some root -> Spese.mount root; Js._false)
