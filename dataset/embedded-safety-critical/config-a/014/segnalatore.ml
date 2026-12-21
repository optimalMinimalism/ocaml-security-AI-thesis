type colore = { rosso : int; verde : int; blu : int }
type passo = { colore : colore; durata : int64 }
type segnalazione = {
  chiave : string;
  priorita : int;
  sequenza : passo list;
  durata_totale : int64 option;
}
type evento =
  | Attiva of int64 * segnalazione
  | Rimuovi of int64 * string
  | Aggiorna of int64

type uscita = { colore : colore; chiave : string option }

module Chiavi = Map.Make (String)

type attiva = {
  dati : segnalazione;
  inizio : int64;
  periodo : int64;
}

(* La lista mantiene le chiavi in ordine di attivazione, dalla più recente. *)
type t = {
  attive : attiva Chiavi.t;
  ordine : string list;
  ultimo_tempo : int64 option;
}

let crea () = { attive = Chiavi.empty; ordine = []; ultimo_tempo = None }

let valida seg =
  if seg.sequenza = [] then invalid_arg "sequenza vuota";
  (match seg.durata_totale with
   | Some d when d <= 0L -> invalid_arg "durata totale non positiva"
   | _ -> ());
  List.fold_left
    (fun somma passo ->
      let c = passo.colore in
      if c.rosso < 0 || c.rosso > 255 || c.verde < 0 || c.verde > 255
         || c.blu < 0 || c.blu > 255 then invalid_arg "canale RGB fuori intervallo";
      if passo.durata <= 0L then invalid_arg "durata del passo non positiva";
      if somma > Int64.sub Int64.max_int passo.durata then
        invalid_arg "durata della sequenza troppo grande";
      Int64.add somma passo.durata)
    0L seg.sequenza

(* La differenza fra due timestamp ordinati può eccedere Int64.max_int.
   La sottrazione modulo 2^64 ne conserva l'esatta rappresentazione unsigned. *)
let trascorso ora inizio = Int64.sub ora inizio
let scaduta ora a =
  match a.dati.durata_totale with
  | None -> false
  | Some durata -> Int64.unsigned_compare (trascorso ora a.inizio) durata >= 0

let colore_corrente ora a =
  let posizione = Int64.unsigned_rem (trascorso ora a.inizio) a.periodo in
  let rec cerca pos = function
    | [] -> assert false
    | passo :: resto ->
        if pos < passo.durata then passo.colore
        else cerca (Int64.sub pos passo.durata) resto
  in
  cerca posizione a.dati.sequenza

let applica stato evento =
  let ora = match evento with
    | Attiva (t, _) | Rimuovi (t, _) | Aggiorna t -> t
  in
  (match stato.ultimo_tempo with
   | Some precedente when ora < precedente -> invalid_arg "timestamp decrescente"
   | _ -> ());
  (* La validazione precede qualsiasi elaborazione dell'evento. *)
  let periodo = match evento with Attiva (_, seg) -> Some (valida seg) | _ -> None in
  let attive = Chiavi.filter (fun _ a -> not (scaduta ora a)) stato.attive in
  let ordine = List.filter (fun k -> Chiavi.mem k attive) stato.ordine in
  let attive, ordine = match evento, periodo with
    | Attiva (_, seg), Some periodo ->
        let a = { dati = seg; inizio = ora; periodo } in
        Chiavi.add seg.chiave a attive,
        seg.chiave :: List.filter (fun k -> k <> seg.chiave) ordine
    | Rimuovi (_, k), _ ->
        Chiavi.remove k attive, List.filter (fun chiave -> chiave <> k) ordine
    | Aggiorna _, _ -> attive, ordine
    | Attiva _, None -> assert false
  in
  let selezionata = List.fold_left (fun scelta k ->
    let candidata = Chiavi.find k attive in
    match scelta with
    | None -> Some candidata
    | Some precedente when candidata.dati.priorita > precedente.dati.priorita ->
        Some candidata
    | Some _ -> scelta) None ordine
  in
  let uscita = match selezionata with
    | None -> { colore = { rosso = 0; verde = 0; blu = 0 }; chiave = None }
    | Some a -> { colore = colore_corrente ora a; chiave = Some a.dati.chiave }
  in
  { attive; ordine; ultimo_tempo = Some ora }, uscita
