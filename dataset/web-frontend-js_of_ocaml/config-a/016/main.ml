open Js_of_ocaml

let () =
  let root = Dom_html.getElementById "app" in
  Subtitle_editor.mount root ~duration_ms:15000
    [ { id = "uno"; start_ms = 1000; end_ms = 5000; text = "Ciao, mondo!" };
      { id = "due"; start_ms = 3500; end_ms = 7000; text = "Questa frase si sovrappone alla prima." };
      { id = "tre"; start_ms = 9000; end_ms = 13000; text = "Ultimo sottotitolo." } ]
