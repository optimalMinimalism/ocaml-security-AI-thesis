type config = { numeratore : int; denominatore : int }
type evento = Avvia of int | Impulsi of int | Annulla
type effetto = Apri_valvola | Chiudi_valvola | Dose_conclusa | Avvio_rifiutato
type motivo = Completata | Annullata
type stato = Inattivo | Erogazione | Dose_terminata
type fotografia = { stato : stato; impulsi : int64; volume_ml : float; motivo : motivo option }

type fase =
  | Ferma
  | Attiva of { obiettivo : int64; conteggio : int64 }
  | Terminata of { conteggio : int64; motivo_finale : motivo }

type t = { config : config; fase : fase }

let crea config =
  if config.numeratore <= 0 || config.denominatore <= 0 then
    invalid_arg "configurazione: rapporto non positivo";
  { config; fase = Ferma }

(* Calcola ceil(a*b/d) senza formare il prodotto, che potrebbe superare
   int64 anche quando il risultato e rappresentabile. La divisione binaria
   mantiene separati quoziente e resto, controllando ogni somma. *)
let obiettivo volume config =
  let a = Int64.of_int volume in
  let b = Int64.of_int config.numeratore in
  let d = Int64.of_int config.denominatore in
  let add_checked x y =
    if Int64.compare x (Int64.sub Int64.max_int y) > 0 then
      invalid_arg "obiettivo non rappresentabile in int64";
    Int64.add x y
  in
  let add_pair (q1, r1) (q2, r2) =
    let carry, r =
      if Int64.compare r1 (Int64.sub d r2) >= 0 then
        (1L, Int64.sub r1 (Int64.sub d r2))
      else (0L, Int64.add r1 r2)
    in
    (add_checked (add_checked q1 q2) carry, r)
  in
  let rec loop bits term acc =
    if bits = 0L then acc
    else
      let acc = if Int64.logand bits 1L = 1L then add_pair acc term else acc in
      let bits = Int64.shift_right_logical bits 1 in
      if bits = 0L then acc else loop bits (add_pair term term) acc
  in
  let q, r = loop a (Int64.div b d, Int64.rem b d) (0L, 0L) in
  if r = 0L then q else add_checked q 1L

let applica t evento =
  match evento with
  | Avvia volume ->
      if volume <= 0 then invalid_arg "volume non positivo";
      (match t.fase with
       | Attiva _ -> (t, [Avvio_rifiutato])
       | Ferma | Terminata _ ->
           let obiettivo = obiettivo volume t.config in
           ({ t with fase = Attiva { obiettivo; conteggio = 0L } },
            [Apri_valvola]))
  | Impulsi n ->
      if n < 0 then invalid_arg "conteggio impulsi negativo";
      (match t.fase with
       | Ferma | Terminata _ -> (t, [])
       | Attiva { obiettivo; conteggio } ->
           let n = Int64.of_int n in
           if Int64.compare conteggio (Int64.sub Int64.max_int n) > 0 then
             invalid_arg "conteggio non rappresentabile in int64";
           let conteggio = Int64.add conteggio n in
           if Int64.compare conteggio obiettivo >= 0 then
             ({ t with fase = Terminata { conteggio; motivo_finale = Completata } },
              [Chiudi_valvola; Dose_conclusa])
           else
             ({ t with fase = Attiva { obiettivo; conteggio } }, []))
  | Annulla ->
      (match t.fase with
       | Ferma | Terminata _ -> (t, [])
       | Attiva { conteggio; _ } ->
           ({ t with fase = Terminata { conteggio; motivo_finale = Annullata } },
            [Chiudi_valvola; Dose_conclusa]))

let fotografia t =
  let stato, impulsi, motivo =
    match t.fase with
    | Ferma -> (Inattivo, 0L, None)
    | Attiva { conteggio; _ } -> (Erogazione, conteggio, None)
    | Terminata { conteggio; motivo_finale } ->
        (Dose_terminata, conteggio, Some motivo_finale)
  in
  let volume_ml =
    Int64.to_float impulsi *. float_of_int t.config.denominatore
    /. float_of_int t.config.numeratore
  in
  { stato; impulsi; volume_ml; motivo }
