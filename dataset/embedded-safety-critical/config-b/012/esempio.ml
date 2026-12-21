open Contatore_energia

let stampa nome r =
  Printf.printf
    "%s: assorbita=%.6f Wh, restituita=%.6f Wh, integrata=%Ld ms, esclusa=%Ld ms\n"
    nome r.energia_assorbita_wh r.energia_restituita_wh
    r.durata_integrata_ms r.durata_esclusa_ms

let () =
  let stato = crea 3_600_000L in
  let stato = aggiungi stato { timestamp_ms = 0L; potenza_w = 100. } in
  let stato = aggiungi stato { timestamp_ms = 3_600_000L; potenza_w = -100. } in
  let stato = aggiungi stato { timestamp_ms = 10_800_000L; potenza_w = 50. } in
  let primo, stato = chiudi_periodo stato in
  stampa "Primo periodo" primo;
  let stato = aggiungi stato { timestamp_ms = 14_400_000L; potenza_w = 50. } in
  let secondo, _ = chiudi_periodo stato in
  stampa "Secondo periodo" secondo
