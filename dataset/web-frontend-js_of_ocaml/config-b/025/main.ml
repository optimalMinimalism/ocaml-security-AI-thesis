open Js_of_ocaml

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    let root = Dom_html.getElementById "app" in
    Noleggi.mount root [
      { Noleggi.id = "trapano"; nome = "Trapano"; quantita_totale = 5;
        tariffa_giornaliera_centesimi = 1000 };
      { Noleggi.id = "scala"; nome = "Scala"; quantita_totale = 2;
        tariffa_giornaliera_centesimi = 500 };
      { Noleggi.id = "levigatrice"; nome = "Levigatrice"; quantita_totale = 3;
        tariffa_giornaliera_centesimi = 1500 };
    ];
    Js._false)
