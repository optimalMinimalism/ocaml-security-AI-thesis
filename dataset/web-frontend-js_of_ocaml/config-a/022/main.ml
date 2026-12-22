open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    let host = Dom_html.getElementById "editor" in
    Mosaico.mount host [|
      "#ffffff"; "#222222"; "#e53935"; "#fb8c00";
      "#fdd835"; "#43a047"; "#1e88e5"; "#8e24aa"
    |];
    Js._false
  )
