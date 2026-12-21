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

type uscita = { colore_corrente : colore; chiave_selezionata : string option }

type attiva = {
  dati : segnalazione;
  inizio : int64;
  periodo : int64;
}

type t = { ultimo : int64 option; attive : attiva list }

let crea () = { ultimo = None; attive = [] }

let valida s =
  (match s.durata_totale with
   | Some d when Int64.compare d 0L <= 0 -> invalid_arg "durata totale non positiva"
   | _ -> ());
  if s.sequenza = [] then invalid_arg "sequenza vuota";
  List.fold_left (fun somma p ->
    let c = p.colore in
    let valido x = x >= 0 && x <= 255 in
    if not (valido c.rosso && valido c.verde && valido c.blu) then
      invalid_arg "canale RGB fuori intervallo";
    if Int64.compare p.durata 0L <= 0 then invalid_arg "durata passo non positiva";
    if Int64.compare somma (Int64.sub Int64.max_int p.durata) > 0 then
      invalid_arg "periodo troppo lungo";
    Int64.add somma p.durata
  ) 0L s.sequenza

(* La differenza fra due timestamp ordinati puo occupare tutti i 64 bit.
   La rappresentiamo come intero senza segno nei bit di un int64. *)
let trascorso ora inizio = Int64.sub ora inizio
let scaduta ora a =
  match a.dati.durata_totale with
  | None -> false
  | Some d -> Int64.unsigned_compare (trascorso ora a.inizio) d >= 0

let colore_a ora a =
  let posizione = Int64.unsigned_rem (trascorso ora a.inizio) a.periodo in
  let rec cerca pos = function
    | [] -> assert false
    | p :: resto ->
        if Int64.compare pos p.durata < 0 then p.colore
        else cerca (Int64.sub pos p.durata) resto
  in
  cerca posizione a.dati.sequenza

let uscita ora attive =
  (* La lista e in ordine di attivazione decrescente: mantenere il primo
     elemento in caso di parita realizza la precedenza piu recente. *)
  let scelta = List.fold_left (fun migliore a ->
    match migliore with
    | None -> Some a
    | Some b when a.dati.priorita > b.dati.priorita -> Some a
    | _ -> migliore
  ) None attive in
  match scelta with
  | None -> { colore_corrente = { rosso = 0; verde = 0; blu = 0 }; chiave_selezionata = None }
  | Some a -> { colore_corrente = colore_a ora a; chiave_selezionata = Some a.dati.chiave }

let applica stato evento =
  let ora = match evento with Attiva (t, _) | Rimuovi (t, _) | Aggiorna t -> t in
  (match stato.ultimo with
   | Some precedente when Int64.compare ora precedente < 0 -> invalid_arg "timestamp decrescente"
   | _ -> ());
  let attive = List.filter (fun a -> not (scaduta ora a)) stato.attive in
  let attive = match evento with
    | Aggiorna _ -> attive
    | Rimuovi (_, chiave) -> List.filter (fun a -> a.dati.chiave <> chiave) attive
    | Attiva (_, dati) ->
        let periodo = valida dati in
        { dati; inizio = ora; periodo } ::
        List.filter (fun a -> a.dati.chiave <> dati.chiave) attive
  in
  ({ ultimo = Some ora; attive }, uscita ora attive)
