open Js_of_ocaml
open Subtitle_editor

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    (match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
     | None -> ()
     | Some root ->
       mount root ~duration_ms:15000
         [ { id = "uno"; start_ms = 1000; end_ms = 5000; text = "Primo sottotitolo" };
           { id = "due"; start_ms = 3000; end_ms = 7000; text = "Sottotitolo sovrapposto" };
           { id = "tre"; start_ms = 9000; end_ms = 13000; text = "Ultimo sottotitolo" } ]);
    Js._false)
