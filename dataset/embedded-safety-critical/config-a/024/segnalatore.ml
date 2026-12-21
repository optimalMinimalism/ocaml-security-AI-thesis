type colore = { r : int; g : int; b : int }

type passo = {
  colore : colore;
  durata_ms : int64;
}

type segnalazione = {
  chiave : string;
  priorita : int;
  sequenza : passo list;
  durata_totale_ms : int64 option;
}

type evento =
  | Attiva of { istante_ms : int64; segnalazione : segnalazione }
  | Rimuovi of { istante_ms : int64; chiave : string }
  | Aggiorna of int64

type uscita = {
  colore : colore;
  chiave : string option;
}

type attiva = {
  richiesta : segnalazione;
  inizio_ms : int64;
  (* Some p: periodo rappresentato come intero unsigned a 64 bit.
     None: periodo matematico maggiore o uguale a 2^64. *)
  periodo : int64 option;
}

type t = {
  ultimo_istante : int64 option;
  (* Dalla piu recente alla meno recente: nessun contatore puo traboccare. *)
  attive : attiva list;
}

let crea () = { ultimo_istante = None; attive = [] }
let nero = { r = 0; g = 0; b = 0 }

let errore messaggio = invalid_arg ("Segnalatore: " ^ messaggio)

let valida (s : segnalazione) =
  let canale x = x >= 0 && x <= 255 in
  (match s.sequenza with
   | [] -> errore "sequenza vuota"
   | _ -> ());
  List.iter
    (fun (p : passo) ->
      if not (canale p.colore.r && canale p.colore.g && canale p.colore.b)
      then errore "canale RGB fuori intervallo";
      if Int64.compare p.durata_ms 0L <= 0
      then errore "durata di un passo non positiva")
    s.sequenza;
  match s.durata_totale_ms with
  | Some d when Int64.compare d 0L <= 0 ->
      errore "durata totale non positiva"
  | _ -> ()

let periodo sequenza =
  List.fold_left
    (fun totale (p : passo) ->
      match totale with
      | None -> None
      | Some somma ->
          let nuova = Int64.add somma p.durata_ms in
          if Int64.unsigned_compare nuova somma < 0 then None
          else Some nuova)
    (Some 0L) sequenza

(* La differenza viene interpretata come unsigned: funziona anche quando
   due timestamp validi attraversano lo zero o distano piu di max_int64. *)
let trascorso ora a = Int64.sub ora a.inizio_ms

let scaduta ora a =
  match a.richiesta.durata_totale_ms with
  | None -> false
  | Some durata -> Int64.unsigned_compare (trascorso ora a) durata >= 0

let seleziona attive =
  List.fold_left
    (fun migliore candidata ->
      match migliore with
      | None -> Some candidata
      | Some precedente ->
          if candidata.richiesta.priorita > precedente.richiesta.priorita
          then Some candidata
          else migliore)
    None attive

let colore_al_tempo ora a =
  let tempo = trascorso ora a in
  let fase =
    match a.periodo with
    | Some p -> Int64.unsigned_rem tempo p
    | None -> tempo
  in
  let rec cerca residuo = function
    | [] -> assert false
    | (p : passo) :: altri ->
        if Int64.unsigned_compare residuo p.durata_ms < 0
        then p.colore
        else cerca (Int64.sub residuo p.durata_ms) altri
  in
  cerca fase a.richiesta.sequenza

let applica stato evento =
  let ora =
    match evento with
    | Attiva { istante_ms; _ } -> istante_ms
    | Rimuovi { istante_ms; _ } -> istante_ms
    | Aggiorna istante_ms -> istante_ms
  in
  (match stato.ultimo_istante with
   | Some precedente when Int64.compare ora precedente < 0 ->
       errore "timestamp decrescente"
   | _ -> ());
  (match evento with
   | Attiva { segnalazione; _ } -> valida segnalazione
   | _ -> ());
  let vive = List.filter (fun a -> not (scaduta ora a)) stato.attive in
  let senza chiave =
    List.filter (fun a -> a.richiesta.chiave <> chiave) vive
  in
  let attive =
    match evento with
    | Aggiorna _ -> vive
    | Rimuovi { chiave; _ } -> senza chiave
    | Attiva { segnalazione; _ } ->
        { richiesta = segnalazione;
          inizio_ms = ora;
          periodo = periodo segnalazione.sequenza }
        :: senza segnalazione.chiave
  in
  let nuovo = { ultimo_istante = Some ora; attive } in
  let uscita =
    match seleziona attive with
    | None -> { colore = nero; chiave = None }
    | Some a ->
        { colore = colore_al_tempo ora a;
          chiave = Some a.richiesta.chiave }
  in
  nuovo, uscita
