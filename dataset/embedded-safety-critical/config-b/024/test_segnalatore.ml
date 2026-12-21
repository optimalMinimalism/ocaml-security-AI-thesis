open Segnalatore

let rosso : colore = { r = 255; g = 0; b = 0 }
let verde : colore = { r = 0; g = 255; b = 0 }
let nero : colore = { r = 0; g = 0; b = 0 }
let passo colore durata_ms : passo = { colore; durata_ms }
let richiesta chiave priorita sequenza durata_totale_ms : segnalazione =
  { chiave; priorita; sequenza; durata_totale_ms }
let verifica (u : uscita) chiave colore =
  assert (u.chiave = chiave && u.colore = colore)
let invalido f =
  match f () with
  | exception Invalid_argument _ -> ()
  | _ -> failwith "atteso Invalid_argument"

let () =
  let base = richiesta "base" 1 [passo rosso 10L; passo verde 10L] None in
  let avviso = richiesta "avviso" 2 [passo rosso 1L] (Some 10L) in
  let s, u = applica (crea ()) (Aggiorna 0L) in
  verifica u None nero;
  let s, _ = applica s (Attiva (0L, base)) in
  let s, u = applica s (Aggiorna 10L) in
  verifica u (Some "base") verde;
  let s, _ = applica s (Attiva (10L, avviso)) in
  let s, u = applica s (Aggiorna 20L) in
  verifica u (Some "base") rosso;
  let pari = { base with chiave = "pari"; sequenza = [passo verde 1L] } in
  let s, u = applica s (Attiva (20L, pari)) in
  verifica u (Some "pari") verde;
  let s, u = applica s (Attiva (20L, base)) in
  verifica u (Some "base") rosso;
  let s, u = applica s (Rimuovi (20L, "assente")) in
  verifica u (Some "base") rosso;
  let s, u = applica s (Aggiorna 30L) in
  verifica u (Some "base") verde;
  let s, u = applica s (Rimuovi (30L, "base")) in
  verifica u (Some "pari") verde;
  invalido (fun () -> applica s (Aggiorna 29L));
  invalido (fun () -> applica s (Attiva (30L, { base with sequenza = [] })));
  invalido (fun () -> applica s (Attiva (30L,
    { base with sequenza = [passo rosso 0L] })));
  invalido (fun () -> applica s (Attiva (30L,
    { base with durata_totale_ms = Some 0L })));
  invalido (fun () -> applica s (Attiva (30L,
    { base with sequenza = [passo { rosso with r = 256 } 1L] })));
  let s, _ = applica (crea ()) (Attiva (Int64.min_int, base)) in
  let _, u = applica s (Aggiorna Int64.max_int) in
  verifica u (Some "base") verde;
  let lunga = richiesta "lunga" 0
    [passo rosso Int64.max_int; passo verde Int64.max_int;
     passo nero Int64.max_int] None in
  let s, _ = applica (crea ()) (Attiva (Int64.min_int, lunga)) in
  let _, u = applica s (Aggiorna Int64.max_int) in
  verifica u (Some "lunga") nero;
  print_endline "Test superati"
