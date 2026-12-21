type config = { numeratore : int; denominatore : int }
type evento = Avvia of int | Impulsi of int | Annulla
type effetto = Apri_valvola | Chiudi_valvola | Dose_conclusa | Avvio_rifiutato
type motivo = Completata | Annullata
type stato = Inattivo | Erogazione | Terminata of motivo
type fotografia = { stato : stato; impulsi : int64; volume_ml : float }

type t = {
  config : config;
  stato : stato;
  impulsi : int64;
  obiettivo : int64;
}

let crea config =
  if config.numeratore <= 0 || config.denominatore <= 0 then
    invalid_arg "configurazione non positiva";
  { config; stato = Inattivo; impulsi = 0L; obiettivo = 0L }

let add a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    invalid_arg "conteggio non rappresentabile";
  Int64.add a b

(* Calcola ceil(a*b/d) senza prodotti intermedi fuori intervallo.
   La divisione binaria mantiene quoziente e resto del prodotto parziale. *)
let obiettivo a b d =
  let rec ciclo bit q r =
    if bit < 0 then if r = 0L then q else add q 1L
    else
      let q = add q q in
      let carry, r =
        if Int64.compare r (Int64.sub d r) >= 0 then
          (1L, Int64.sub r (Int64.sub d r))
        else (0L, Int64.add r r)
      in
      let q = add q carry in
      let q, r =
        if Int64.logand a (Int64.shift_left 1L bit) = 0L then (q, r)
        else
          let q = add q (Int64.div b d) in
          let x = Int64.rem b d in
          if Int64.compare r (Int64.sub d x) >= 0 then
            (add q 1L, Int64.sub r (Int64.sub d x))
          else (q, Int64.add r x)
      in
      ciclo (bit - 1) q r
  in
  ciclo 62 0L 0L

let applica t evento =
  match evento with
  | Avvia volume ->
      if volume <= 0 then invalid_arg "volume non positivo";
      (match t.stato with
       | Erogazione -> (t, [Avvio_rifiutato])
       | Inattivo | Terminata _ ->
           let target = obiettivo (Int64.of_int volume)
               (Int64.of_int t.config.numeratore)
               (Int64.of_int t.config.denominatore) in
           ({ t with stato = Erogazione; impulsi = 0L; obiettivo = target },
            [Apri_valvola]))
  | Impulsi n ->
      if n < 0 then invalid_arg "conteggio negativo";
      (match t.stato with
       | Inattivo | Terminata _ -> (t, [])
       | Erogazione ->
           let impulsi = add t.impulsi (Int64.of_int n) in
           if Int64.compare impulsi t.obiettivo >= 0 then
             ({ t with impulsi; stato = Terminata Completata },
              [Chiudi_valvola; Dose_conclusa])
           else ({ t with impulsi }, []))
  | Annulla ->
      (match t.stato with
       | Erogazione ->
           ({ t with stato = Terminata Annullata },
            [Chiudi_valvola; Dose_conclusa])
       | Inattivo | Terminata _ -> (t, []))

let fotografia t =
  { stato = t.stato;
    impulsi = t.impulsi;
    volume_ml = Int64.to_float t.impulsi
                *. float_of_int t.config.denominatore
                /. float_of_int t.config.numeratore }
