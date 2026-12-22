open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    (match Dom_html.getElementById_opt "editor" with
    | None -> ()
    | Some container ->
        Mosaico.mount container [|
          "#ffffff"; "#202124"; "#e53935"; "#fb8c00";
          "#fdd835"; "#43a047"; "#1e88e5"; "#8e24aa"
        |]);
    Js._false
  )
