open Segnalatore

let passo r g b durata_ms : passo =
  { colore = { r; g; b }; durata_ms }

let mostra ora (u : uscita) =
  Printf.printf "%Ld ms: %s RGB(%d,%d,%d)\n"
    ora
    (match u.chiave with None -> "nessuna" | Some k -> k)
    u.colore.r u.colore.g u.colore.b

let () =
  let base = {
    chiave = "base";
    priorita = 1;
    sequenza = [passo 0 255 0 1000L; passo 0 0 255 1000L];
    durata_totale_ms = None;
  } in
  let allarme = {
    chiave = "allarme";
    priorita = 10;
    sequenza = [passo 255 0 0 200L];
    durata_totale_ms = Some 1000L;
  } in
  let eventi = [
    0L, Attiva { istante_ms = 0L; segnalazione = base };
    500L, Attiva { istante_ms = 500L; segnalazione = allarme };
    1499L, Aggiorna 1499L;
    1500L, Aggiorna 1500L;
    2000L, Aggiorna 2000L;
    2100L, Rimuovi { istante_ms = 2100L; chiave = "base" };
  ] in
  ignore (List.fold_left
    (fun stato (ora, evento) ->
      let nuovo, uscita = applica stato evento in
      mostra ora uscita;
      nuovo)
    (crea ()) eventi)
