type config = {
  assestamento_ms : int64;
  scadenza_movimento_ms : int64;
  scadenza_lettura_ms : int64;
  tentativi_massimi : int;
}

type campione = { id : string; posizione : int; letture_richieste : int }
type risultato_lettura = Valore of float | Errore of string
type evento =
  | Avvia of int64 * campione list
  | Posizione_raggiunta of int64 * int64
  | Lettura of int64 * int64 * risultato_lettura
  | Tick of int64 | Pausa of int64 | Riprendi of int64 | Annulla of int64

type risultato = Misurato of { media : float; numero_letture : int } | Non_misurato of string | Non_elaborato
type motivo_lotto = Completato | Movimento_scaduto of string | Annullato
type riepilogo = { motivo : motivo_lotto; risultati : (campione * risultato) list }
type effetto =
  | Muovi of int64 * campione | Acquisisci of int64 * campione | Arresta
  | Campione_concluso of campione * risultato | Lotto_concluso of riepilogo | Avvio_rifiutato

type fase = Inattivo | Movimento of int64 | Assestamento | Acquisizione of int64 | In_pausa | Concluso
type fotografia = {
  fase : fase; campione_corrente : campione option; pausa_richiesta : bool;
  risultati_prodotti : (campione * risultato) list; riepilogo : riepilogo option;
}

type deadline = int64 option
(* None indica una scadenza oltre Int64.max_int. *)
type stato_fase =
  | Attesa | Spostamento of int64 * deadline | Stabilizzazione of deadline
  | Lettura_attesa of int64 * deadline | Sospeso | Terminato of riepilogo

type t = {
  config : config; fase_i : stato_fase; restanti : campione list;
  fatti_rev : (campione * risultato) list; pausa : bool;
  media : float; riuscite : int; tentativi : int;
  prossimo_id : int64 option; ultimo_tempo : int64 option;
}

let crea config =
  if config.assestamento_ms <= 0L || config.scadenza_movimento_ms <= 0L ||
     config.scadenza_lettura_ms <= 0L || config.tentativi_massimi <= 0 then
    invalid_arg "configurazione non valida";
  { config; fase_i = Attesa; restanti = []; fatti_rev = []; pausa = false;
    media = 0.; riuscite = 0; tentativi = 0; prossimo_id = Some 1L; ultimo_tempo = None }

let scadenza now durata =
  if now > Int64.sub Int64.max_int durata then None else Some (Int64.add now durata)

let id_nuovo t = match t.prossimo_id with
  | None -> invalid_arg "identificatori operazione esauriti"
  | Some id ->
      let prossimo_id = if id = Int64.max_int then None else Some (Int64.succ id) in
      (id, { t with prossimo_id })

let corrente t = match t.restanti with x :: _ -> x | [] -> failwith "stato interno non valido"
let muovi now t =
  let c = corrente t in
  let id, t = id_nuovo t in
  ({ t with fase_i = Spostamento (id, scadenza now t.config.scadenza_movimento_ms);
            media = 0.; riuscite = 0; tentativi = 0 }, [Muovi (id, c)])
let acquisisci now t =
  let c = corrente t in
  let id, t = id_nuovo t in
  ({ t with fase_i = Lettura_attesa (id, scadenza now t.config.scadenza_lettura_ms);
            tentativi = t.tentativi + 1 }, [Acquisisci (id, c)])
let concludi motivo t =
  let risultati = List.rev t.fatti_rev @ List.map (fun c -> (c, Non_elaborato)) t.restanti in
  let r = { motivo; risultati } in
  ({ t with fase_i = Terminato r; restanti = []; pausa = false }, [Lotto_concluso r])
let completa_campione now risultato t =
  let c = corrente t in
  let resto = List.tl t.restanti in
  let t = { t with restanti = resto; fatti_rev = (c, risultato) :: t.fatti_rev;
                   media = 0.; riuscite = 0; tentativi = 0 } in
  let t, effetti =
    if resto = [] then concludi Completato t
    else if t.pausa then ({ t with fase_i = Sospeso }, [])
    else muovi now t in
  (t, Campione_concluso (c, risultato) :: effetti)
let fallimento now motivo t =
  if t.tentativi >= t.config.tentativi_massimi then completa_campione now (Non_misurato motivo) t
  else acquisisci now t

(* L'avanzamento usa il timestamp dell'evento, non quello della scadenza:
   i nuovi comandi partono nell'istante in cui il coordinatore viene chiamato. *)
let avanza now t = match t.fase_i with
  | Spostamento (_, Some d) when d <= now ->
      let c = corrente t in
      let t, effetti = concludi (Movimento_scaduto c.id) t in
      (t, Arresta :: effetti)
  | Stabilizzazione (Some d) when d <= now -> acquisisci now t
  | Lettura_attesa (_, Some d) when d <= now -> fallimento now "timeout" t
  | _ -> (t, [])

let timestamp = function
  | Avvia (t, _) | Posizione_raggiunta (t, _) | Lettura (t, _, _)
  | Tick t | Pausa t | Riprendi t | Annulla t -> t
let attivo = function Attesa | Terminato _ -> false | _ -> true
let valida_lotto cs =
  if cs = [] then invalid_arg "lotto vuoto";
  let visti = Hashtbl.create (List.length cs) in
  List.iter (fun c ->
    if c.posizione < 0 || c.letture_richieste <= 0 || Hashtbl.mem visti c.id then
      invalid_arg "campione non valido o identificatore duplicato";
    Hashtbl.add visti c.id ()) cs
let finito x = match classify_float x with FP_nan | FP_infinite -> false | _ -> true

let applica t evento =
  let now = timestamp evento in
  (match t.ultimo_tempo with Some precedente when now < precedente -> invalid_arg "timestamp decrescente" | _ -> ());
  (match evento with Lettura (_, _, Valore x) when not (finito x) -> invalid_arg "lettura non finita" | _ -> ());
  let t = { t with ultimo_tempo = Some now } in
  match evento with
  | Annulla _ ->
      if attivo t.fase_i then
        let t, effetti = concludi Annullato t in (t, Arresta :: effetti)
      else (t, [])
  | _ ->
      let t, temporali = avanza now t in
      let t, effetti = match evento with
        | Avvia (_, cs) ->
            if attivo t.fase_i then (t, [Avvio_rifiutato])
            else (valida_lotto cs;
              muovi now { t with restanti = cs; fatti_rev = []; pausa = false;
                                  media = 0.; riuscite = 0; tentativi = 0 })
        | Posizione_raggiunta (_, id) ->
            (match t.fase_i with
             | Spostamento (atteso, _) when id = atteso ->
                 ({ t with fase_i = Stabilizzazione (scadenza now t.config.assestamento_ms) }, [])
             | _ -> (t, []))
        | Lettura (_, id, esito) ->
            (match t.fase_i with
             | Lettura_attesa (atteso, _) when id = atteso ->
                 (match esito with
                  | Errore motivo -> fallimento now motivo t
                  | Valore x ->
                      let n = t.riuscite + 1 in
                      (* Media incrementale pesata: evita overflow nella somma e nella differenza. *)
                      let media = if n = 1 then x else
                        t.media *. (float_of_int (n - 1) /. float_of_int n) +. x /. float_of_int n in
                      let t = { t with media; riuscite = n; tentativi = 0 } in
                      if n = (corrente t).letture_richieste then
                        completa_campione now (Misurato { media; numero_letture = n }) t
                      else acquisisci now t)
             | _ -> (t, []))
        | Pausa _ -> if attivo t.fase_i then ({ t with pausa = true }, []) else (t, [])
        | Riprendi _ ->
            (match t.fase_i with
             | Sospeso -> muovi now { t with pausa = false }
             | f when attivo f -> ({ t with pausa = false }, [])
             | _ -> (t, []))
        | Tick _ | Annulla _ -> (t, [])
      in (t, temporali @ effetti)

let fotografia t =
  let fase, riepilogo = match t.fase_i with
    | Attesa -> (Inattivo, None) | Spostamento (id, _) -> (Movimento id, None)
    | Stabilizzazione _ -> (Assestamento, None) | Lettura_attesa (id, _) -> (Acquisizione id, None)
    | Sospeso -> (In_pausa, None) | Terminato r -> (Concluso, Some r) in
  let campione_corrente = match t.fase_i, t.restanti with
    | (Spostamento _ | Stabilizzazione _ | Lettura_attesa _), c :: _ -> Some c
    | _ -> None in
  { fase; campione_corrente; pausa_richiesta = t.pausa;
    risultati_prodotti = List.rev t.fatti_rev; riepilogo }
