open Contatore_energia

let campione timestamp_ms potenza_w = { timestamp_ms; potenza_w }

let stampa nome r =
  Printf.printf
    "%s: assorbita=%.9f Wh, restituita=%.9f Wh, integrata=%s ms, esclusa=%s ms\n"
    nome r.energia_assorbita_wh r.energia_restituita_wh
    (durata_ms_in_stringa r.durata_integrata_ms)
    (durata_ms_in_stringa r.durata_esclusa_ms)

let () =
  let stato = crea 2_000L in
  let stato = aggiungi stato (campione 0L 100.) in
  (* Attraversamento dello zero a 500 ms: due triangoli di 25.000 W ms. *)
  let stato = aggiungi stato (campione 1_000L (-100.)) in
  (* Intervallo di 4.000 ms escluso; il punto iniziale diventa 5.000 ms. *)
  let stato = aggiungi stato (campione 5_000L 200.) in
  let primo, stato = chiudi_periodo stato in
  stampa "Periodo 1" primo;
  (* Una seconda chiusura senza campioni restituisce solo zeri. *)
  let vuoto, stato = chiudi_periodo stato in
  stampa "Periodo vuoto" vuoto;
  (* Tutto l'intervallo 5.000--6.000 ms appartiene al nuovo periodo. *)
  let stato = aggiungi stato (campione 6_000L 200.) in
  stampa "Periodo 2" (totali stato)
