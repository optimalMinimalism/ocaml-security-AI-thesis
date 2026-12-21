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
  massimo_ms : int64;
  ultimo : campione option;
  corrente : riepilogo;
}

let zero = {
  energia_assorbita_wh = 0.;
  energia_restituita_wh = 0.;
  durata_integrata_ms = 0L;
  durata_esclusa_ms = 0L;
}

let crea massimo_ms =
  if Int64.compare massimo_ms 0L <= 0 then
    invalid_arg "crea: la durata massima deve essere positiva";
  { massimo_ms; ultimo = None; corrente = zero }

let somma_durata a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    invalid_arg "aggiungi: durata totale non rappresentabile";
  Int64.add a b

let durata precedente successivo =
  if Int64.compare successivo precedente <= 0 then
    invalid_arg "aggiungi: timestamp non strettamente crescente";
  let d = Int64.sub successivo precedente in
  if Int64.compare d 0L <= 0 then
    invalid_arg "aggiungi: intervallo non rappresentabile";
  d

let finito x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

(* Le aree sono calcolate in Wh. Dividere prima la durata evita di
   moltiplicare direttamente una potenza per i millisecondi. *)
let energie p0 p1 d =
  let ore = Int64.to_float d /. 3_600_000. in
  if p0 >= 0. && p1 >= 0. then
    (((p0 /. 2.) +. (p1 /. 2.)) *. ore, 0.)
  else if p0 <= 0. && p1 <= 0. then
    (0., (((-. p0) /. 2.) +. ((-. p1) /. 2.)) *. ore)
  else
    let a = abs_float p0 and b = abs_float p1 in
    (* Normalizzazione per evitare overflow nel calcolo di a + b. *)
    let scala = max a b in
    let an = a /. scala and bn = b /. scala in
    let frazione_iniziale = an /. (an +. bn) in
    let frazione_finale = bn /. (an +. bn) in
    let prima = (a /. 2.) *. (ore *. frazione_iniziale) in
    let seconda = (b /. 2.) *. (ore *. frazione_finale) in
    if p0 > 0. then (prima, seconda) else (seconda, prima)

let aggiungi stato campione =
  if not (finito campione.potenza_w) then
    invalid_arg "aggiungi: potenza non finita";
  match stato.ultimo with
  | None -> { stato with ultimo = Some campione }
  | Some precedente ->
      let d = durata precedente.timestamp_ms campione.timestamp_ms in
      let corrente = stato.corrente in
      let corrente =
        if Int64.compare d stato.massimo_ms > 0 then
          { corrente with
            durata_esclusa_ms = somma_durata corrente.durata_esclusa_ms d }
        else
          let assorbita, restituita =
            energie precedente.potenza_w campione.potenza_w d
          in
          { energia_assorbita_wh = corrente.energia_assorbita_wh +. assorbita;
            energia_restituita_wh = corrente.energia_restituita_wh +. restituita;
            durata_integrata_ms = somma_durata corrente.durata_integrata_ms d;
            durata_esclusa_ms = corrente.durata_esclusa_ms }
      in
      { stato with ultimo = Some campione; corrente }

let totali stato = stato.corrente

let chiudi_periodo stato =
  (stato.corrente, { stato with corrente = zero })
