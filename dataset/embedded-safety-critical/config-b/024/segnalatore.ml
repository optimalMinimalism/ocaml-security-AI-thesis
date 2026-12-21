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
  | Attiva of int64 * segnalazione
  | Rimuovi of int64 * string
  | Aggiorna of int64

type uscita = {
  colore : colore;
  chiave : string option;
}

type active = {
  richiesta : segnalazione;
  inizio : int64;
  (* Some: somma esatta unsigned a 64 bit. None: somma >= 2^64. *)
  ciclo : int64 option;
}

type t = {
  ultimo : int64 option;
  (* Ordine dalla piu recente attivazione alla meno recente. *)
  attive : active list;
}

let crea () = { ultimo = None; attive = [] }
let nero : colore = { r = 0; g = 0; b = 0 }
let errore messaggio = invalid_arg ("Segnalatore: " ^ messaggio)

let valida (s : segnalazione) =
  if s.sequenza = [] then errore "sequenza vuota";
  List.iter
    (fun (p : passo) ->
      let valido n = n >= 0 && n <= 255 in
      if not (valido p.colore.r && valido p.colore.g && valido p.colore.b)
      then errore "canale RGB fuori intervallo";
      if Int64.compare p.durata_ms 0L <= 0 then
        errore "durata del passo non positiva")
    s.sequenza;
  match s.durata_totale_ms with
  | Some d when Int64.compare d 0L <= 0 ->
      errore "durata totale non positiva"
  | _ -> ()

let durata_ciclo passi =
  List.fold_left
    (fun somma (p : passo) ->
      match somma with
      | None -> None
      | Some n ->
          let prossimo = Int64.add n p.durata_ms in
          if Int64.unsigned_compare prossimo n < 0 then None
          else Some prossimo)
    (Some 0L) passi

(* Con timestamp signed non decrescenti, la differenza matematica e'
   compresa in 0..2^64-1. La sottrazione modulare la rappresenta quindi
   esattamente come unsigned, anche attraversando lo zero. *)
let trascorso ora a = Int64.sub ora a.inizio

let viva ora a =
  match a.richiesta.durata_totale_ms with
  | None -> true
  | Some d -> Int64.unsigned_compare (trascorso ora a) d < 0

let colore_corrente ora a =
  let tempo = trascorso ora a in
  let fase =
    match a.ciclo with
    | Some ciclo -> Int64.unsigned_rem tempo ciclo
    | None -> tempo
  in
  let rec cerca residuo = function
    | [] -> assert false
    | (p : passo) :: altri ->
        if Int64.unsigned_compare residuo p.durata_ms < 0 then p.colore
        else cerca (Int64.sub residuo p.durata_ms) altri
  in
  cerca fase a.richiesta.sequenza

let seleziona attive =
  List.fold_left
    (fun migliore candidato ->
      match migliore with
      | None -> Some candidato
      | Some precedente ->
          if candidato.richiesta.priorita > precedente.richiesta.priorita
          then Some candidato
          else migliore)
    None attive

let applica stato evento =
  let ora =
    match evento with
    | Attiva (ora, _) | Rimuovi (ora, _) | Aggiorna ora -> ora
  in
  (match stato.ultimo with
   | Some precedente when Int64.compare ora precedente < 0 ->
       errore "timestamp decrescente"
   | _ -> ());
  (match evento with Attiva (_, s) -> valida s | _ -> ());
  let attive = List.filter (viva ora) stato.attive in
  let senza chiave =
    List.filter (fun a -> a.richiesta.chiave <> chiave) attive
  in
  let attive =
    match evento with
    | Aggiorna _ -> attive
    | Rimuovi (_, chiave) -> senza chiave
    | Attiva (_, richiesta) ->
        { richiesta; inizio = ora; ciclo = durata_ciclo richiesta.sequenza }
        :: senza richiesta.chiave
  in
  let uscita =
    match seleziona attive with
    | None -> { colore = nero; chiave = None }
    | Some a ->
        { colore = colore_corrente ora a;
          chiave = Some a.richiesta.chiave }
  in
  ({ ultimo = Some ora; attive }, uscita)
