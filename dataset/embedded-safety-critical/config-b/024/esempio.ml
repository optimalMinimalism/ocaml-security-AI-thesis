open Segnalatore

let rosso : colore = { r = 255; g = 0; b = 0 }
let verde : colore = { r = 0; g = 255; b = 0 }
let giallo : colore = { r = 255; g = 255; b = 0 }

let base = {
  chiave = "base";
  priorita = 1;
  sequenza = [
    { colore = rosso; durata_ms = 500L };
    { colore = verde; durata_ms = 500L };
  ];
  durata_totale_ms = None;
}

let avviso = {
  chiave = "avviso";
  priorita = 10;
  sequenza = [{ colore = giallo; durata_ms = 100L }];
  durata_totale_ms = Some 300L;
}

let mostra ora stato evento =
  let stato, uscita = applica stato evento in
  Printf.printf "%Ld ms: %s RGB(%d,%d,%d)\n"
    ora
    (Option.value uscita.chiave ~default:"nessuna")
    uscita.colore.r uscita.colore.g uscita.colore.b;
  stato

let () =
  let stato = mostra 0L (crea ()) (Attiva (0L, base)) in
  let stato = mostra 250L stato (Attiva (250L, avviso)) in
  let stato = mostra 549L stato (Aggiorna 549L) in
  let stato = mostra 550L stato (Aggiorna 550L) in
  ignore (mostra 600L stato (Rimuovi (600L, "base")))
