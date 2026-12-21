type campione = {
  timestamp_ms : int64;
  potenza_w : float;
}

type riepilogo = {
  energia_assorbita_wh : float;
  energia_restituita_wh : float;
  durata_integrata_ms : int64;
  durata_esclusa_ms : int64;
}

type t = {
  duree_max_ms : int64;
  ultimo : campione option;
  riepilogo : riepilogo;
}

let nullo = {
  energia_assorbita_wh = 0.;
  energia_restituita_wh = 0.;
  durata_integrata_ms = 0L;
  durata_esclusa_ms = 0L;
}

let errore messaggio = invalid_arg ("Contatore_energia: " ^ messaggio)

let finito x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let crea duree_max_ms =
  if Int64.compare duree_max_ms 0L <= 0 then
    errore "durata massima non positiva";
  { duree_max_ms; ultimo = None; riepilogo = nullo }

let somma_durate a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    errore "overflow del totale di durata";
  Int64.add a b

let distanza prima dopo =
  if Int64.compare dopo prima <= 0 then
    errore "timestamp non strettamente crescente";
  (* Se prima e' negativo, verifica la sottrazione prima di eseguirla. *)
  if Int64.compare prima 0L < 0 &&
     Int64.compare dopo (Int64.add Int64.max_int prima) > 0 then
    errore "intervallo non rappresentabile in int64";
  Int64.sub dopo prima

let energie p q dt =
  let ore = Int64.to_float dt /. 3_600_000. in
  if p >= 0. && q >= 0. then
    ((0.5 *. p +. 0.5 *. q) *. ore, 0.)
  else if p <= 0. && q <= 0. then
    (0., (0.5 *. abs_float p +. 0.5 *. abs_float q) *. ore)
  else
    let a = abs_float p and b = abs_float q in
    (* Normalizzazione: a+b potrebbe traboccare anche con potenze finite.
       Le due frazioni sono calcolate separatamente per evitare 1-f. *)
    let scala = max a b in
    let an = a /. scala and bn = b /. scala in
    let denominatore = an +. bn in
    let prima = (0.5 *. a) *. (ore *. (an /. denominatore)) in
    let seconda = (0.5 *. b) *. (ore *. (bn /. denominatore)) in
    if p > 0. then (prima, seconda) else (seconda, prima)

let aggiungi stato campione =
  if not (finito campione.potenza_w) then errore "potenza non finita";
  match stato.ultimo with
  | None -> { stato with ultimo = Some campione }
  | Some precedente ->
      let dt = distanza precedente.timestamp_ms campione.timestamp_ms in
      let r = stato.riepilogo in
      let riepilogo =
        if Int64.compare dt stato.duree_max_ms > 0 then
          { r with durata_esclusa_ms = somma_durate r.durata_esclusa_ms dt }
        else
          let durata_integrata_ms = somma_durate r.durata_integrata_ms dt in
          let assorbita, restituita =
            energie precedente.potenza_w campione.potenza_w dt
          in
          let energia_assorbita_wh = r.energia_assorbita_wh +. assorbita in
          let energia_restituita_wh = r.energia_restituita_wh +. restituita in
          if not (finito energia_assorbita_wh && finito energia_restituita_wh)
          then errore "overflow energetico";
          { energia_assorbita_wh; energia_restituita_wh;
            durata_integrata_ms; durata_esclusa_ms = r.durata_esclusa_ms }
      in
      { stato with ultimo = Some campione; riepilogo }

let totali stato = stato.riepilogo

let chiudi_periodo stato =
  (stato.riepilogo, { stato with riepilogo = nullo })
