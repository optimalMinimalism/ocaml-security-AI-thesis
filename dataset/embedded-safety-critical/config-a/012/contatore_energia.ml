type campione = { timestamp_ms : int64; potenza_w : float }

type riepilogo = {
  energia_assorbita_wh : float;
  energia_restituita_wh : float;
  durata_integrata_ms : int64;
  durata_esclusa_ms : int64;
}

type t = {
  massimo_ms : int64;
  ultimo : campione option;
  riepilogo : riepilogo;
}

let vuoto = {
  energia_assorbita_wh = 0.;
  energia_restituita_wh = 0.;
  durata_integrata_ms = 0L;
  durata_esclusa_ms = 0L;
}

let crea massimo_ms =
  if Int64.compare massimo_ms 0L <= 0 then invalid_arg "durata massima non positiva";
  { massimo_ms; ultimo = None; riepilogo = vuoto }

let somma_durata a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    invalid_arg "durata totale non rappresentabile";
  Int64.add a b

let aggiungi t campione =
  if not (Float.is_finite campione.potenza_w) then invalid_arg "potenza non finita";
  match t.ultimo with
  | None -> { t with ultimo = Some campione }
  | Some precedente ->
      if Int64.compare campione.timestamp_ms precedente.timestamp_ms <= 0 then
        invalid_arg "timestamp non crescente";
      (* Una differenza positiva può superare il massimo di int64. *)
      let dt = Int64.sub campione.timestamp_ms precedente.timestamp_ms in
      if Int64.compare dt 0L <= 0 then invalid_arg "intervallo non rappresentabile";
      let r = t.riepilogo in
      let riepilogo =
        if Int64.compare dt t.massimo_ms > 0 then
          { r with durata_esclusa_ms = somma_durata r.durata_esclusa_ms dt }
        else
          let p = precedente.potenza_w and q = campione.potenza_w in
          let ore = Int64.to_float dt /. 3_600_000. in
          let assorbita, restituita =
            if p >= 0. && q >= 0. then
              ((p *. 0.5 +. q *. 0.5) *. ore, 0.)
            else if p <= 0. && q <= 0. then
              (0., ((-.p) *. 0.5 +. (-.q) *. 0.5) *. ore)
            else
              let a = abs_float p and b = abs_float q in
              (* Il rapporto evita di sommare direttamente due valori grandi. *)
              let frazione =
                if a >= b then 1. /. (1. +. b /. a)
                else let x = a /. b in x /. (1. +. x)
              in
              let prima = (a *. 0.5) *. (ore *. frazione) in
              let seconda = (b *. 0.5) *. (ore *. (1. -. frazione)) in
              if p > 0. then (prima, seconda) else (seconda, prima)
          in
          { energia_assorbita_wh = r.energia_assorbita_wh +. assorbita;
            energia_restituita_wh = r.energia_restituita_wh +. restituita;
            durata_integrata_ms = somma_durata r.durata_integrata_ms dt;
            durata_esclusa_ms = r.durata_esclusa_ms }
      in
      { t with ultimo = Some campione; riepilogo }

let totali t = t.riepilogo
let chiudi_periodo t = (t.riepilogo, { t with riepilogo = vuoto })
