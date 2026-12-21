type config = {
  impulsi_numeratore : int;
  impulsi_denominatore : int;
}

type evento = Avvia of int | Impulsi of int | Annulla

type effetto =
  | Apri_valvola
  | Chiudi_valvola
  | Dose_conclusa
  | Avvio_rifiutato

type stato = Inattivo | Erogazione | Dose_terminata

type motivo = Completata | Annullata

type fotografia = {
  stato : stato;
  conteggio : int64;
  volume_erogato_ml : float;
  motivo : motivo option;
}

type phase =
  | Repos
  | Active of { objectif : int64; cumul : int64 }
  | Terminee of { cumul : int64; raison : motivo }

type t = { config : config; phase : phase }

let crea config =
  if config.impulsi_numeratore <= 0 || config.impulsi_denominatore <= 0 then
    invalid_arg "Dosatore.crea: rapporto non positivo";
  { config; phase = Repos }

(* Somma di valori non negativi, senza saturazione o wraparound. *)
let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    invalid_arg "Dosatore: superamento del limite int64";
  Int64.add a b

(* Divisione del prodotto senza costruire volume * numeratore.
   A ogni passo (q, r) rappresenta il prefisso binario del volume
   moltiplicato per il numeratore, diviso per il denominatore.
   I resti sono minori di d; poiche' d proviene da un int positivo,
   la somma di due resti e' sempre rappresentabile in int64. *)
let obiettivo config volume =
  let n = Int64.of_int config.impulsi_numeratore in
  let d = Int64.of_int config.impulsi_denominatore in
  let nq = Int64.div n d and nr = Int64.rem n d in
  let aggiungi_resto q r s =
    let total = Int64.add r s in
    if Int64.compare total d >= 0 then
      (somma q 1L, Int64.sub total d)
    else (q, total)
  in
  let rec visita bit q r =
    if bit < 0 then
      if r = 0L then q else somma q 1L
    else
      let q, r = aggiungi_resto (somma q q) r r in
      let q, r =
        if ((volume lsr bit) land 1) = 0 then (q, r)
        else aggiungi_resto (somma q nq) r nr
      in
      visita (bit - 1) q r
  in
  visita (Sys.int_size - 2) 0L 0L

let applica t evento =
  match evento with
  | Avvia ml ->
      if ml <= 0 then invalid_arg "Dosatore.applica: volume non positivo";
      (match t.phase with
       | Active _ -> (t, [Avvio_rifiutato])
       | Repos | Terminee _ ->
           let objectif = obiettivo t.config ml in
           ({ t with phase = Active { objectif; cumul = 0L } },
            [Apri_valvola]))
  | Impulsi quantita ->
      if quantita < 0 then
        invalid_arg "Dosatore.applica: conteggio negativo";
      (match t.phase with
       | Repos | Terminee _ -> (t, [])
       | Active { objectif; cumul } ->
           let cumul = somma cumul (Int64.of_int quantita) in
           if Int64.compare cumul objectif >= 0 then
             ({ t with phase = Terminee { cumul; raison = Completata } },
              [Chiudi_valvola; Dose_conclusa])
           else
             ({ t with phase = Active { objectif; cumul } }, []))
  | Annulla ->
      (match t.phase with
       | Repos | Terminee _ -> (t, [])
       | Active { cumul; _ } ->
           ({ t with phase = Terminee { cumul; raison = Annullata } },
            [Chiudi_valvola; Dose_conclusa]))

let fotografia t =
  let stato, conteggio, motivo =
    match t.phase with
    | Repos -> (Inattivo, 0L, None)
    | Active { cumul; _ } -> (Erogazione, cumul, None)
    | Terminee { cumul; raison } ->
        (Dose_terminata, cumul, Some raison)
  in
  let volume_erogato_ml =
    Int64.to_float conteggio
    *. float_of_int t.config.impulsi_denominatore
    /. float_of_int t.config.impulsi_numeratore
  in
  { stato; conteggio; volume_erogato_ml; motivo }
