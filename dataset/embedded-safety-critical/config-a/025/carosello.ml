type config = {
  assestamento_ms : int64;
  movimento_ms : int64;
  lettura_ms : int64;
  max_tentativi : int;
}

type campione = { id : string; posizione : int; letture_richieste : int }

type evento =
  | Avvia of int64 * campione list
  | Posizione_raggiunta of int64 * int64
  | Lettura of int64 * int64 * (float, string) result
  | Tick of int64
  | Pausa of int64
  | Riprendi of int64
  | Annulla of int64

type risultato =
  | Misurato of { media : float; letture : int }
  | Non_misurato of string
  | Non_elaborato

type esito_campione = { campione : campione; risultato : risultato }
type motivo = Completato | Movimento_scaduto of string | Annullato
type riepilogo = { motivo : motivo; risultati : esito_campione list }

type effetto =
  | Muovi of { operazione : int64; campione : campione }
  | Acquisisci of { operazione : int64; campione : campione }
  | Arresta
  | Campione_concluso of esito_campione
  | Lotto_concluso of riepilogo
  | Avvio_rifiutato of string

type fase =
  | Inattivo
  | Movimento of { operazione : int64; scadenza : int64 option }
  | Assestamento of { scadenza : int64 option }
  | Acquisizione of { operazione : int64; scadenza : int64 option }
  | In_pausa
  | Concluso

type fotografia = {
  fase : fase;
  campione_corrente : campione option;
  pausa_richiesta : bool;
  risultati : esito_campione list;
  riepilogo : riepilogo option;
}

type t = {
  config : config;
  phase : fase;
  restants : campione list;
  produits_rev : esito_campione list;
  pause : bool;
  bilan : riepilogo option;
  dernier_temps : int64 option;
  dernier_id : int64;
  succes : int;
  moyenne : float;
  tentatives : int;
}

let crea config =
  if config.assestamento_ms <= 0L || config.movimento_ms <= 0L
     || config.lettura_ms <= 0L || config.max_tentativi <= 0 then
    invalid_arg "Carosello.crea: configurazione non valida";
  { config; phase = Inattivo; restants = []; produits_rev = [];
    pause = false; bilan = None; dernier_temps = None; dernier_id = 0L;
    succes = 0; moyenne = 0.; tentatives = 0 }

let actif t = match t.phase with Inattivo | Concluso -> false | _ -> true

let corrente t = match t.restants with
  | c :: _ -> c
  | [] -> failwith "Carosello: stato interno incoerente"

let fotografia t : fotografia =
  { fase = t.phase;
    campione_corrente = (match t.restants with c :: _ -> Some c | [] -> None);
    pausa_richiesta = t.pause;
    risultati = List.rev t.produits_rev;
    riepilogo = t.bilan }

let scadenza ora durata =
  if ora > Int64.sub Int64.max_int durata then None
  else Some (Int64.add ora durata)

let raggiunta ora = function Some d -> ora >= d | None -> false

let nuovo_id t =
  if t.dernier_id = Int64.max_int then
    failwith "Carosello: identificatori esauriti";
  let operazione = Int64.succ t.dernier_id in
  { t with dernier_id = operazione }, operazione

let muovi t ora =
  let t, operazione = nuovo_id t in
  let campione = corrente t in
  { t with phase = Movimento {
      operazione; scadenza = scadenza ora t.config.movimento_ms };
    succes = 0; moyenne = 0.; tentatives = 0 },
  [Muovi { operazione; campione }]

let acquisisci t ora =
  let t, operazione = nuovo_id t in
  let campione = corrente t in
  { t with phase = Acquisizione {
      operazione; scadenza = scadenza ora t.config.lettura_ms };
    tentatives = t.tentatives + 1 },
  [Acquisisci { operazione; campione }]

let termina t motivo arresto =
  let non_elaborati = List.map
      (fun campione -> { campione; risultato = Non_elaborato }) t.restants in
  let riepilogo = {
    motivo; risultati = List.rev_append t.produits_rev non_elaborati } in
  { t with phase = Concluso; restants = []; pause = false;
    bilan = Some riepilogo; succes = 0; moyenne = 0.; tentatives = 0 },
  (if arresto then [Arresta; Lotto_concluso riepilogo]
   else [Lotto_concluso riepilogo])

let concludi_campione t ora risultato =
  let esito = { campione = corrente t; risultato } in
  let restants = match t.restants with _ :: xs -> xs | [] -> assert false in
  let t = { t with restants; produits_rev = esito :: t.produits_rev;
                   succes = 0; moyenne = 0.; tentatives = 0 } in
  let t, effetti = match restants with
    | [] -> termina t Completato false
    | _ when t.pause -> { t with phase = In_pausa }, []
    | _ -> muovi t ora
  in
  t, Campione_concluso esito :: effetti

let fallimento t ora motivo =
  if t.tentatives < t.config.max_tentativi then acquisisci t ora
  else concludi_campione t ora (Non_misurato motivo)

let avanza_tempo t ora =
  match t.phase with
  | Movimento { scadenza; _ } when raggiunta ora scadenza ->
      termina t (Movimento_scaduto (corrente t).id) true
  | Assestamento { scadenza } when raggiunta ora scadenza -> acquisisci t ora
  | Acquisizione { scadenza; _ } when raggiunta ora scadenza ->
      fallimento t ora "timeout"
  | _ -> t, []

let valida_lotto campioni =
  let ids = Hashtbl.create 16 in
  let rec visita = function
    | [] -> true
    | c :: cs ->
        if c.posizione < 0 || c.letture_richieste <= 0
           || Hashtbl.mem ids c.id then false
        else (Hashtbl.add ids c.id (); visita cs)
  in
  campioni <> [] && visita campioni

let finito x = match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

(* Media incrementale: evita sia la somma potenzialmente traboccante,
   sia la sottrazione di valori grandi con segni opposti. *)
let aggiorna_media media n valore =
  if n = 0 then valore
  else
    let denominatore = float_of_int (n + 1) in
    if (media >= 0.) = (valore >= 0.) then
      media +. (valore -. media) /. denominatore
    else
      media *. (float_of_int n /. denominatore)
      +. valore /. denominatore

let timestamp = function
  | Avvia (ora, _) | Posizione_raggiunta (ora, _)
  | Lettura (ora, _, _) | Tick ora | Pausa ora | Riprendi ora | Annulla ora -> ora

let gestisci t ora = function
  | Avvia (_, campioni) ->
      if actif t then t, [Avvio_rifiutato "lotto attivo"]
      else if not (valida_lotto campioni) then
        t, [Avvio_rifiutato "lotto non valido"]
      else muovi { t with restants = campioni; produits_rev = [];
                          pause = false; bilan = None } ora
  | Posizione_raggiunta (_, id) ->
      (match t.phase with
       | Movimento { operazione; _ } when id = operazione ->
           { t with phase = Assestamento {
               scadenza = scadenza ora t.config.assestamento_ms } }, []
       | _ -> t, [])
  | Lettura (_, id, risultato) ->
      (match t.phase with
       | Acquisizione { operazione; _ } when id = operazione ->
           (match risultato with
            | Error motivo -> fallimento t ora motivo
            | Ok valore when not (finito valore) ->
                fallimento t ora "valore non finito"
            | Ok valore ->
                let moyenne = aggiorna_media t.moyenne t.succes valore in
                let succes = t.succes + 1 in
                let t = { t with succes; moyenne; tentatives = 0 } in
                if succes = (corrente t).letture_richieste then
                  concludi_campione t ora (Misurato { media = moyenne; letture = succes })
                else acquisisci t ora)
       | _ -> t, [])
  | Pausa _ when actif t -> { t with pause = true }, []
  | Riprendi _ when actif t ->
      let t = { t with pause = false } in
      (match t.phase with In_pausa -> muovi t ora | _ -> t, [])
  | Annulla _ when actif t -> termina t Annullato true
  | Tick _ | Pausa _ | Riprendi _ | Annulla _ -> t, []

let applica t evento =
  let ora = timestamp evento in
  (match t.dernier_temps with
   | Some precedente when ora < precedente ->
       invalid_arg "Carosello.applica: timestamp decrescente"
   | _ -> ());
  let t = { t with dernier_temps = Some ora } in
  match evento with
  | Annulla _ -> gestisci t ora evento
  | _ ->
      let t, temporali = avanza_tempo t ora in
      let t, effetti = gestisci t ora evento in
      t, temporali @ effetti
