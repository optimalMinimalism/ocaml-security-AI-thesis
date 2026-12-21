type config = {
  numeratore : int;
  denominatore : int;
}

type evento = Avvia of int | Impulsi of int | Annulla

type stato = Inattivo | Erogazione | Terminata

type motivo = Completata | Annullata

type fotografia = {
  stato : stato;
  impulsi_accumulati : int64;
  volume_erogato_ml : float;
  volume_richiesto_ml : int option;
  impulsi_obiettivo : int64 option;
  motivo : motivo option;
}

type effetto =
  | Apri_valvola
  | Chiudi_valvola
  | Dose_conclusa of fotografia
  | Avvio_rifiutato

type dose = {
  richiesta : int;
  obiettivo : int64;
  accumulati : int64;
}

type fase =
  | Riposo
  | Attiva of dose
  | Finita of dose * motivo

type t = {
  config : config;
  fase : fase;
}

let crea config =
  if config.numeratore <= 0 || config.denominatore <= 0 then
    invalid_arg "Dosatore.crea: rapporto non positivo";
  { config; fase = Riposo }

(* Tutti gli operandi di questa funzione sono non negativi. *)
let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    invalid_arg "Dosatore: conteggio oltre Int64.max_int";
  Int64.add a b

(* Divisione del prodotto senza costruire volume * numeratore.
   Ogni passo ricostruisce quoziente e resto del prefisso binario.
   I resti sono minori di denominatore, che proviene da un int positivo:
   la somma di due resti e' quindi rappresentabile con int64. *)
let obiettivo config volume =
  let n = Int64.of_int config.numeratore in
  let d = Int64.of_int config.denominatore in
  let nq = Int64.div n d in
  let nr = Int64.rem n d in
  let normalizza q r =
    if Int64.compare r d >= 0 then
      (somma q 1L, Int64.sub r d)
    else
      (q, r)
  in
  let rec calcola v =
    if v = 0 then (0L, 0L)
    else
      let q, r = calcola (v / 2) in
      let q, r = normalizza (somma q q) (Int64.add r r) in
      if v mod 2 = 0 then (q, r)
      else normalizza (somma q nq) (Int64.add r nr)
  in
  let q, r = calcola volume in
  if r = 0L then q else somma q 1L

let fotografia t =
  let descrivi stato dose motivo =
    {
      stato;
      impulsi_accumulati = dose.accumulati;
      volume_erogato_ml =
        Int64.to_float dose.accumulati
        *. float_of_int t.config.denominatore
        /. float_of_int t.config.numeratore;
      volume_richiesto_ml = Some dose.richiesta;
      impulsi_obiettivo = Some dose.obiettivo;
      motivo;
    }
  in
  match t.fase with
  | Riposo ->
      {
        stato = Inattivo;
        impulsi_accumulati = 0L;
        volume_erogato_ml = 0.;
        volume_richiesto_ml = None;
        impulsi_obiettivo = None;
        motivo = None;
      }
  | Attiva dose -> descrivi Erogazione dose None
  | Finita (dose, motivo) -> descrivi Terminata dose (Some motivo)

let termina t dose motivo =
  let nuovo = { t with fase = Finita (dose, motivo) } in
  (nuovo, [Chiudi_valvola; Dose_conclusa (fotografia nuovo)])

let applica t evento =
  match evento with
  | Avvia volume ->
      if volume <= 0 then
        invalid_arg "Dosatore.applica: volume non positivo";
      (match t.fase with
       | Attiva _ -> (t, [Avvio_rifiutato])
       | Riposo | Finita _ ->
           let dose = {
             richiesta = volume;
             obiettivo = obiettivo t.config volume;
             accumulati = 0L;
           } in
           ({ t with fase = Attiva dose }, [Apri_valvola]))
  | Impulsi conteggio ->
      if conteggio < 0 then
        invalid_arg "Dosatore.applica: conteggio negativo";
      (match t.fase with
       | Riposo | Finita _ -> (t, [])
       | Attiva dose ->
           let dose = {
             dose with
             accumulati = somma dose.accumulati (Int64.of_int conteggio);
           } in
           if Int64.compare dose.accumulati dose.obiettivo >= 0 then
             termina t dose Completata
           else
             ({ t with fase = Attiva dose }, []))
  | Annulla ->
      (match t.fase with
       | Attiva dose -> termina t dose Annullata
       | Riposo | Finita _ -> (t, []))
