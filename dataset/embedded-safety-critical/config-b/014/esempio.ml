open Segnalatore

let mostra (stato, risultato) =
  let c = risultato.colore_corrente in
  Printf.printf "chiave=%s RGB=(%d,%d,%d)\n"
    (Option.value risultato.chiave_selezionata ~default:"nessuna")
    c.rosso c.verde c.blu;
  stato

let () =
  let rosso = { rosso = 255; verde = 0; blu = 0 } in
  let blu = { rosso = 0; verde = 0; blu = 255 } in
  let base = { chiave = "base"; priorita = 1;
               sequenza = [{ colore = rosso; durata = 100L }];
               durata_totale = None } in
  let avviso = { chiave = "avviso"; priorita = 2;
                 sequenza = [{ colore = blu; durata = 100L }];
                 durata_totale = Some 200L } in
  let s = mostra (applica (crea ()) (Attiva (0L, base))) in
  let s = mostra (applica s (Attiva (50L, avviso))) in
  ignore (mostra (applica s (Aggiorna 250L)))
