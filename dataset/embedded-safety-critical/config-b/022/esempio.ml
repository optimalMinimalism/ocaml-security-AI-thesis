open Contatore_energia

let campione timestamp_ms potenza_w = { timestamp_ms; potenza_w }

let stampa nome r =
  Printf.printf
    "%s: assorbita=%.9f Wh, restituita=%.9f Wh, integrata=%Ld ms, esclusa=%Ld ms\n"
    nome r.energia_assorbita_wh r.energia_restituita_wh
    r.durata_integrata_ms r.durata_esclusa_ms

let () =
  let s = crea 2_000L in
  let s = aggiungi s (campione 0L 100.) in
  (* Attraversamento dello zero: due triangoli di uguale energia. *)
  let s = aggiungi s (campione 1_000L (-100.)) in
  (* 4 secondi: intervallo escluso; il riferimento diventa 5000 ms. *)
  let s = aggiungi s (campione 5_000L 50.) in
  let primo, s = chiudi_periodo s in
  stampa "Periodo 1" primo;
  let vuoto, s = chiudi_periodo s in
  stampa "Chiusura consecutiva" vuoto;
  (* Tutto l'intervallo 5000--6000 appartiene al nuovo periodo. *)
  let s = aggiungi s (campione 6_000L 50.) in
  stampa "Periodo 2" (totali s)
