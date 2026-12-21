open Segnalatore

let mostra ora uscita =
  let c = uscita.colore in
  Printf.printf "%Ld ms: %s RGB(%d,%d,%d)\n" ora
    (match uscita.chiave with None -> "nessuna" | Some k -> k)
    c.rosso c.verde c.blu

let () =
  let base = {
    chiave = "base"; priorita = 1;
    sequenza = [
      { colore = { rosso = 0; verde = 255; blu = 0 }; durata = 100L };
      { colore = { rosso = 0; verde = 0; blu = 255 }; durata = 100L }
    ];
    durata_totale = None;
  } in
  let avviso = {
    chiave = "avviso"; priorita = 2;
    sequenza = [{ colore = { rosso = 255; verde = 0; blu = 0 }; durata = 100L }];
    durata_totale = Some 100L;
  } in
  let s, u = applica (crea ()) (Attiva (0L, base)) in
  mostra 0L u;
  let s, u = applica s (Attiva (50L, avviso)) in
  mostra 50L u;
  let _, u = applica s (Aggiorna 150L) in
  mostra 150L u
