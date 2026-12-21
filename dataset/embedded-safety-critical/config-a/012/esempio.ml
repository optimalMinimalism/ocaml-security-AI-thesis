open Contatore_energia

let mostra titolo r =
  Printf.printf "%s: assorbita=%.6f Wh, restituita=%.6f Wh, integrata=%Ld ms, esclusa=%Ld ms\n"
    titolo r.energia_assorbita_wh r.energia_restituita_wh
    r.durata_integrata_ms r.durata_esclusa_ms

let () =
  let t = crea 10_000L in
  let t = aggiungi t { timestamp_ms = 0L; potenza_w = 100. } in
  let t = aggiungi t { timestamp_ms = 10_000L; potenza_w = -100. } in
  let t = aggiungi t { timestamp_ms = 30_000L; potenza_w = 50. } in
  let periodo, t = chiudi_periodo t in
  mostra "Periodo chiuso" periodo;
  let t = aggiungi t { timestamp_ms = 35_000L; potenza_w = 50. } in
  mostra "Nuovo periodo" (totali t)
