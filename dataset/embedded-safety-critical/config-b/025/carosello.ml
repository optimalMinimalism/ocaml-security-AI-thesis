type config = {
  assestamento_ms : int64;
  movimento_ms : int64;
  lettura_ms : int64;
  max_tentativi : int;
}

type campione = { id : string; posizione : int; letture : int }

type esito =
  | Misurato of { media : float; numero_letture : int }
  | Non_misurato of string
  | Non_elaborato

type risultato = { campione : campione; esito : esito }

type motivo_lotto = Completato | Movimento_scaduto of string | Annullato

type riepilogo = { motivo : motivo_lotto; risultati : risultato list }

type evento =
  | Avvia of int64 * campione list
  | Posizione_raggiunta of int64 * int64
  | Lettura of int64 * int64 * (float, string) result
  | Tick of int64
  | Pausa of int64
  | Riprendi of int64
  | Annulla of int64

type effetto =
  | Muovi of { operazione : int64; campione : campione }
  | Acquisisci of { operazione : int64; campione : campione }
  | Arresta
  | Campione_concluso of risultato
  | Lotto_concluso of riepilogo
  | Avvio_rifiutato

type fase =
  | Inattivo
  | Movimento of int64
  | Assestamento
  | Acquisizione of int64
  | In_pausa
  | Terminato of motivo_lotto

type photographie_interne = unit

type photographie_unused = unit

type photographie_placeholder = unit

type photographie_marker = unit

type photographie_tag = unit

type photographie_aux = unit

type fotografia = {
  fase : fase;
  campione_corrente : campione option;
  pausa_richiesta : bool;
  risultati : risultato list;
}

type attente =
  | Deplacement of int64 * int64
  | Stabilisation of int64
  | Mesure of {
      operation : int64;
      debut : int64;
      tentative : int;
      nombre : int;
      moyenne : float;
    }
  | Suspendu

type lot = {
  restants : campione list;
  conclus : risultato list;
  pause : bool;
  attente : attente;
}

type statut = Libre | Actif of lot | Fini of riepilogo

type t = {
  config : config;
  dernier_id : int64;
  dernier_temps : int64 option;
  statut : statut;
}

let crea config =
  if config.assestamento_ms <= 0L || config.movimento_ms <= 0L
     || config.lettura_ms <= 0L || config.max_tentativi <= 0
  then invalid_arg "Carosello.crea: configurazione non valida";
  { config; dernier_id = 0L; dernier_temps = None; statut = Libre }

let valide_lot samples =
  if samples = [] then invalid_arg "Carosello: lotto vuoto";
  let ids = Hashtbl.create 16 in
  List.iter (fun (c : campione) ->
    if c.posizione < 0 || c.letture <= 0 || Hashtbl.mem ids c.id then
      invalid_arg "Carosello: campione non valido o identificatore duplicato";
    Hashtbl.add ids c.id ()) samples

let nouvel_id t =
  if t.dernier_id = Int64.max_int then
    invalid_arg "Carosello: identificatori esauriti";
  let id = Int64.succ t.dernier_id in
  { t with dernier_id = id }, id

let courant lot =
  match lot.restants with
  | c :: _ -> c
  | [] -> failwith "Carosello: invariante interna"

(* Una scadenza oltre max_int non e' raggiungibile da un timestamp int64.
   Non si usa sottrazione di timestamp, che potrebbe traboccare. *)
let scaduto debut durata ora =
  debut <= Int64.sub Int64.max_int durata
  && ora >= Int64.add debut durata

let muovi t lot ora =
  let t, operazione = nouvel_id t in
  let campione = courant lot in
  let lot = { lot with attente = Deplacement (operazione, ora) } in
  { t with statut = Actif lot }, [Muovi { operazione; campione }]

let acquisisci t lot ora tentative nombre moyenne =
  let t, operazione = nouvel_id t in
  let campione = courant lot in
  let attente = Mesure {
    operation = operazione; debut = ora; tentative; nombre; moyenne
  } in
  { t with statut = Actif { lot with attente } },
  [Acquisisci { operazione; campione }]

let termine t lot motivo arresta =
  let non_elaborati = List.map (fun campione ->
    { campione; esito = Non_elaborato }) lot.restants in
  let risultati = List.rev_append lot.conclus non_elaborati in
  let riepilogo = { motivo; risultati } in
  { t with statut = Fini riepilogo },
  (if arresta then [Arresta; Lotto_concluso riepilogo]
   else [Lotto_concluso riepilogo])

let conclude_campione t lot ora esito =
  let risultato = { campione = courant lot; esito } in
  let restants = List.tl lot.restants in
  let lot = { lot with restants; conclus = risultato :: lot.conclus } in
  let t, effetti =
    if restants = [] then termine t lot Completato false
    else if lot.pause then
      { t with statut = Actif { lot with attente = Suspendu } }, []
    else muovi t lot ora
  in
  t, Campione_concluso risultato :: effetti

let fallimento t lot ora tentative nombre moyenne motivo =
  if tentative >= t.config.max_tentativi then
    conclude_campione t lot ora (Non_misurato motivo)
  else acquisisci t lot ora (tentative + 1) nombre moyenne

let avance t ora =
  match t.statut with
  | Actif lot ->
      (match lot.attente with
       | Deplacement (_, debut)
         when scaduto debut t.config.movimento_ms ora ->
           termine t lot (Movimento_scaduto (courant lot).id) true
       | Stabilisation debut
         when scaduto debut t.config.assestamento_ms ora ->
           acquisisci t lot ora 1 0 0.
       | Mesure m when scaduto m.debut t.config.lettura_ms ora ->
           fallimento t lot ora m.tentative m.nombre m.moyenne "timeout"
       | _ -> t, [])
  | _ -> t, []

let finito x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

(* Media incrementale senza sommare tutti i valori. Per segni opposti
   evita anche il possibile overflow della differenza. *)
let media precedente valore numero =
  if numero = 1 then valore
  else
    let n = float_of_int numero in
    if (precedente >= 0.) = (valore >= 0.) then
      precedente +. (valore -. precedente) /. n
    else precedente *. ((n -. 1.) /. n) +. valore /. n

let tratta t ora evento =
  match evento, t.statut with
  | Avvia _, Actif _ -> t, [Avvio_rifiutato]
  | Avvia (_, samples), (Libre | Fini _) ->
      valide_lot samples;
      muovi t { restants = samples; conclus = []; pause = false;
                 attente = Suspendu } ora
  | Posizione_raggiunta (_, id), Actif lot ->
      (match lot.attente with
       | Deplacement (atteso, _) when id = atteso ->
           { t with statut = Actif {
               lot with attente = Stabilisation ora } }, []
       | _ -> t, [])
  | Lettura (_, id, risultato), Actif lot ->
      (match lot.attente with
       | Mesure m when id = m.operation ->
           (match risultato with
            | Ok valore when finito valore ->
                let numero = m.nombre + 1 in
                let moyenne = media m.moyenne valore numero in
                if numero = (courant lot).letture then
                  conclude_campione t lot ora
                    (Misurato { media = moyenne; numero_letture = numero })
                else acquisisci t lot ora 1 numero moyenne
            | Ok _ ->
                fallimento t lot ora m.tentative m.nombre m.moyenne
                  "valore_non_finito"
            | Error motivo ->
                fallimento t lot ora m.tentative m.nombre m.moyenne motivo)
       | _ -> t, [])
  | Pausa _, Actif lot ->
      { t with statut = Actif { lot with pause = true } }, []
  | Riprendi _, Actif lot ->
      let lot = { lot with pause = false } in
      (match lot.attente with
       | Suspendu -> muovi t lot ora
       | _ -> { t with statut = Actif lot }, [])
  | Annulla _, Actif lot -> termine t lot Annullato true
  | _ -> t, []

let timestamp = function
  | Avvia (ora, _) | Posizione_raggiunta (ora, _)
  | Lettura (ora, _, _) | Tick ora | Pausa ora | Riprendi ora
  | Annulla ora -> ora

let applica t evento =
  let ora = timestamp evento in
  (match t.dernier_temps with
   | Some precedente when ora < precedente ->
       invalid_arg "Carosello.applica: timestamp decrescente"
   | _ -> ());
  let t = { t with dernier_temps = Some ora } in
  match evento with
  | Annulla _ -> tratta t ora evento
  | _ ->
      let t, prima = avance t ora in
      let t, dopo = tratta t ora evento in
      t, prima @ dopo

let fotografia t =
  match t.statut with
  | Libre -> { fase = Inattivo; campione_corrente = None;
               pausa_richiesta = false; risultati = [] }
  | Fini riepilogo ->
      { fase = Terminato riepilogo.motivo; campione_corrente = None;
        pausa_richiesta = false; risultati = riepilogo.risultati }
  | Actif lot ->
      let fase, campione_corrente =
        match lot.attente with
        | Suspendu -> In_pausa, None
        | Deplacement (id, _) -> Movimento id, Some (courant lot)
        | Stabilisation _ -> Assestamento, Some (courant lot)
        | Mesure m -> Acquisizione m.operation, Some (courant lot)
      in
      { fase; campione_corrente; pausa_richiesta = lot.pause;
        risultati = List.rev lot.conclus }
