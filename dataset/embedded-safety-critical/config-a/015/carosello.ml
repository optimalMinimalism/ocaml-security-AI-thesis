type config = {
  assestamento : int64;
  scadenza_movimento : int64;
  scadenza_lettura : int64;
  tentativi_massimi : int;
}

type campione = { id : string; posizione : int; letture_richieste : int }
type esito_lettura = Valore of float | Errore of string

type evento =
  | Avvia of int64 * campione list
  | Posizione_raggiunta of int64 * int64
  | Lettura of int64 * int64 * esito_lettura
  | Tick of int64 | Pausa of int64 | Riprendi of int64 | Annulla of int64

type risultato = Misurato of { media : float; numero_letture : int }
  | Non_misurato of string | Non_elaborato

type motivo_lotto = Completato | Movimento_scaduto of string | Annullato
type riepilogo = { motivo : motivo_lotto; risultati : (campione * risultato) list }

type effetto = Muovi of int64 * campione | Acquisisci of int64 * campione
  | Arresta | Campione_concluso of campione * risultato
  | Lotto_concluso of riepilogo | Avvio_rifiutato

type fase = Inattivo | Movimento | Assestamento | Acquisizione | In_pausa | Concluso

type fotografia = {
  fase : fase;
  campione_corrente : campione option;
  pausa_richiesta : bool;
  risultati_prodotti : (campione * risultato) list;
  riepilogo : riepilogo option;
}

type attesa =
  | Nessuna
  | En_route of int64 * int64
  | Stabilizzazione of int64
  | Lecture of int64 * int64
  | Sospeso
  | Termine of riepilogo

type t = {
  config : config;
  prossimo_id : int64 option;
  ultimo_tempo : int64 option;
  attesa : attesa;
  restanti : campione list;
  prodotti_rev : (campione * risultato) list;
  pausa : bool;
  riuscite : int;
  media : float;
  tentativi : int;
}

let crea config =
  if config.assestamento <= 0L || config.scadenza_movimento <= 0L
     || config.scadenza_lettura <= 0L || config.tentativi_massimi <= 0
  then invalid_arg "configurazione non valida";
  { config; prossimo_id = Some 1L; ultimo_tempo = None; attesa = Nessuna;
    restanti = []; prodotti_rev = []; pausa = false; riuscite = 0;
    media = 0.; tentativi = 0 }

let fotografia s =
  let fase = match s.attesa with
    | Nessuna -> Inattivo | En_route _ -> Movimento
    | Stabilizzazione _ -> Assestamento | Lecture _ -> Acquisizione
    | Sospeso -> In_pausa | Termine _ -> Concluso in
  let campione_corrente = match s.attesa, s.restanti with
    | (En_route _ | Stabilizzazione _ | Lecture _), c :: _ -> Some c
    | _ -> None in
  { fase; campione_corrente; pausa_richiesta = s.pausa;
    risultati_prodotti = List.rev s.prodotti_rev;
    riepilogo = (match s.attesa with Termine r -> Some r | _ -> None) }

let corrente s = match s.restanti with c :: _ -> c | [] -> assert false

(* Il confronto evita overflow anche quando la scadenza matematica supera max_int. *)
let raggiunta inizio durata ora =
  Int64.compare ora inizio >= 0 &&
  Int64.unsigned_compare (Int64.sub ora inizio) durata >= 0

let nuovo_id s = match s.prossimo_id with
  | None -> invalid_arg "identificatori di operazione esauriti"
  | Some id ->
      let prossimo_id = if id = Int64.max_int then None else Some (Int64.succ id) in
      id, { s with prossimo_id }

let muovi ora s =
  let id, s = nuovo_id s in
  { s with attesa = En_route (id, ora) }, [Muovi (id, corrente s)]

let acquisisci ora s =
  let id, s = nuovo_id s in
  { s with attesa = Lecture (id, ora); tentativi = s.tentativi + 1 },
  [Acquisisci (id, corrente s)]

let termina motivo s =
  let risultati = List.rev s.prodotti_rev @ List.map (fun c -> c, Non_elaborato) s.restanti in
  let r = { motivo; risultati } in
  { s with attesa = Termine r; restanti = []; pausa = false }, [Lotto_concluso r]

let conclude_campione ora risultato s =
  let c = corrente s in
  let restanti = List.tl s.restanti in
  let s = { s with restanti; prodotti_rev = (c, risultato) :: s.prodotti_rev;
                   riuscite = 0; media = 0.; tentativi = 0 } in
  let s, effetti = match restanti with
    | [] -> termina Completato s
    | _ when s.pausa -> { s with attesa = Sospeso; pausa = false }, []
    | _ -> muovi ora s in
  s, Campione_concluso (c, risultato) :: effetti

let fallimento ora motivo s =
  if s.tentativi >= s.config.tentativi_massimi then
    conclude_campione ora (Non_misurato motivo) s
  else acquisisci ora s

let avance_tempo ora s =
  match s.attesa with
  | En_route (_, debut) when raggiunta debut s.config.scadenza_movimento ora ->
      let id = (corrente s).id in
      let s, effetti = termina (Movimento_scaduto id) s in
      s, Arresta :: effetti
  | Stabilizzazione debut when raggiunta debut s.config.assestamento ora ->
      acquisisci ora s
  | Lecture (_, debut) when raggiunta debut s.config.scadenza_lettura ora ->
      fallimento ora "timeout" s
  | _ -> s, []

let valida_lotto lotto =
  if lotto = [] then invalid_arg "lotto vuoto";
  let ids = Hashtbl.create (List.length lotto) in
  List.iter (fun c ->
    if c.posizione < 0 || c.letture_richieste <= 0 || Hashtbl.mem ids c.id
    then invalid_arg "campione non valido o identificatore duplicato";
    Hashtbl.add ids c.id ()) lotto

let tempo = function
  | Avvia (t, _) | Posizione_raggiunta (t, _) | Lettura (t, _, _)
  | Tick t | Pausa t | Riprendi t | Annulla t -> t

let attivo = function En_route _ | Stabilizzazione _ | Lecture _ | Sospeso -> true | _ -> false

let applica s evento =
  let ora = tempo evento in
  (match s.ultimo_tempo with Some t when ora < t -> invalid_arg "timestamp decrescente" | _ -> ());
  let s = { s with ultimo_tempo = Some ora } in
  match evento with
  | Annulla _ when attivo s.attesa ->
      let s, effetti = termina Annullato s in s, Arresta :: effetti
  | _ ->
      let s, precedenti = avance_tempo ora s in
      let s, effetti = match evento with
        | Avvia (_, lotto) ->
            if attivo s.attesa then s, [Avvio_rifiutato]
            else begin
              valida_lotto lotto;
              muovi ora { s with restanti = lotto; prodotti_rev = []; pausa = false;
                                 riuscite = 0; media = 0.; tentativi = 0 }
            end
        | Posizione_raggiunta (_, id) ->
            (match s.attesa with
             | En_route (atteso, _) when id = atteso -> { s with attesa = Stabilizzazione ora }, []
             | _ -> s, [])
        | Lettura (_, id, esito) ->
            (match s.attesa with
             | Lecture (atteso, _) when id = atteso ->
                 (match esito with
                  | Errore motivo -> fallimento ora motivo s
                  | Valore x ->
                      if not (Float.is_finite x) then invalid_arg "lettura non finita";
                      let n = s.riuscite + 1 in
                      (* Questa forma evita l'overflow della somma e della differenza. *)
                      let media = if n = 1 then x else
                        s.media *. (float_of_int (n - 1) /. float_of_int n) +.
                        x /. float_of_int n in
                      let s = { s with riuscite = n; media; tentativi = 0 } in
                      if n = (corrente s).letture_richieste then
                        conclude_campione ora (Misurato { media; numero_letture = n }) s
                      else acquisisci ora s)
             | _ -> s, [])
        | Pausa _ ->
            (match s.attesa with
             | En_route _ | Stabilizzazione _ | Lecture _ -> { s with pausa = true }, []
             | _ -> s, [])
        | Riprendi _ ->
            (match s.attesa with
             | Sospeso -> muovi ora { s with pausa = false }
             | En_route _ | Stabilizzazione _ | Lecture _ -> { s with pausa = false }, []
             | _ -> s, [])
        | Tick _ | Annulla _ -> s, [] in
      s, precedenti @ effetti
