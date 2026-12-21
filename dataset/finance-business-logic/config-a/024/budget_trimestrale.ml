type configurazione = {
  dotazioni : int64 * int64 * int64 * int64;
  tetto_riporto : int64;
}

type stato_prenotazione = Aperta | Confermata of int64 | Annullata

type prenotazione = {
  id : string;
  trimestre : int;
  importo_prenotato : int64;
  stato_prenotazione : stato_prenotazione;
}

type trimestre = {
  numero : int;
  dotazione : int64;
  riporto_ricevuto : int64;
  spesa_effettiva : int64;
  prenotato : int64;
  disponibile : int64;
}

type riepilogo = {
  numero : int;
  dotazione : int64;
  riporto_ricevuto : int64;
  spesa_effettiva : int64;
  residuo : int64;
  riporto_trasferibile : int64;
}

type comando =
  | Apri_successivo
  | Prenota of string * int64
  | Conferma of string * int64
  | Annulla of string
  | Chiudi

type esito =
  | Trimestre_aperto of trimestre
  | Prenotata of prenotazione
  | Confermata_prenotazione of prenotazione
  | Annullata_prenotazione of prenotazione
  | Trimestre_chiuso of riepilogo

type errore =
  | Trimestre_gia_aperto
  | Nessun_trimestre_aperto
  | Anno_terminato
  | Importo_prenotazione_non_positivo
  | Importo_effettivo_negativo
  | Identificativo_duplicato of string
  | Prenotazione_inesistente of string
  | Prenotazione_non_modificabile of string
  | Prenotazioni_ancora_aperte
  | Budget_insufficiente of { richiesto : int64; disponibile : int64 }
  | Superamento_int64

module Ids = Map.Make (String)

type stato = {
  configurazione : configurazione;
  ultimo_aperto : int;
  corrente : trimestre option;
  riporto : int64;
  registrazioni : prenotazione Ids.t;
  chiusi_inversi : riepilogo list;
}

let inizializza configurazione =
  let a, b, c, d = configurazione.dotazioni in
  if List.exists (fun x -> x < 0L)
       [a; b; c; d; configurazione.tetto_riporto]
  then invalid_arg "Budget_trimestrale.inizializza: importi negativi";
  { configurazione; ultimo_aperto = 0; corrente = None; riporto = 0L;
    registrazioni = Ids.empty; chiusi_inversi = [] }

let trimestre_corrente s = s.corrente
let disponibilita_corrente s =
  Option.map (fun (t : trimestre) -> t.disponibile) s.corrente
let prenotazioni s = List.map snd (Ids.bindings s.registrazioni)
let riepiloghi s = List.rev s.chiusi_inversi

let dotazione configurazione n =
  let a, b, c, d = configurazione.dotazioni in
  match n with
  | 1 -> a | 2 -> b | 3 -> c | 4 -> d
  | _ -> invalid_arg "numero trimestre interno non valido"

let apri s =
  match s.corrente with
  | Some _ -> Error Trimestre_gia_aperto
  | None when s.ultimo_aperto = 4 -> Error Anno_terminato
  | None ->
      let numero = s.ultimo_aperto + 1 in
      let dotazione = dotazione s.configurazione numero in
      let riporto_ricevuto = Int64.min s.riporto s.configurazione.tetto_riporto in
      if dotazione > Int64.sub Int64.max_int riporto_ricevuto then
        Error Superamento_int64
      else
        let t : trimestre = {
          numero; dotazione; riporto_ricevuto;
          spesa_effettiva = 0L; prenotato = 0L;
          disponibile = Int64.add dotazione riporto_ricevuto;
        } in
        Ok ({ s with ultimo_aperto = numero; corrente = Some t;
                     riporto = 0L }, Trimestre_aperto t)

let prenota s (t : trimestre) id importo =
  if importo <= 0L then Error Importo_prenotazione_non_positivo
  else if Ids.mem id s.registrazioni then Error (Identificativo_duplicato id)
  else if importo > t.disponibile then
    Error (Budget_insufficiente { richiesto = importo;
                                 disponibile = t.disponibile })
  else
    let p = { id; trimestre = t.numero; importo_prenotato = importo;
              stato_prenotazione = Aperta } in
    let t = { t with
      prenotato = Int64.add t.prenotato importo;
      disponibile = Int64.sub t.disponibile importo;
    } in
    Ok ({ s with corrente = Some t;
                 registrazioni = Ids.add id p s.registrazioni }, Prenotata p)

let trova_aperta s (t : trimestre) id =
  match Ids.find_opt id s.registrazioni with
  | None -> Error (Prenotazione_inesistente id)
  | Some p ->
      match p.stato_prenotazione with
      | Aperta when p.trimestre = t.numero -> Ok p
      | _ -> Error (Prenotazione_non_modificabile id)

let conferma s (t : trimestre) id effettivo =
  if effettivo < 0L then Error Importo_effettivo_negativo
  else
    match trova_aperta s t id with
    | Error e -> Error e
    | Ok p ->
        (* La somma è al massimo il budget totale, già verificato all'apertura. *)
        let utilizzabile = Int64.add t.disponibile p.importo_prenotato in
        if effettivo > utilizzabile then
          Error (Budget_insufficiente { richiesto = effettivo;
                                       disponibile = utilizzabile })
        else
          let p = { p with stato_prenotazione = Confermata effettivo } in
          let t = { t with
            spesa_effettiva = Int64.add t.spesa_effettiva effettivo;
            prenotato = Int64.sub t.prenotato p.importo_prenotato;
            disponibile = Int64.sub utilizzabile effettivo;
          } in
          Ok ({ s with corrente = Some t;
                       registrazioni = Ids.add id p s.registrazioni },
              Confermata_prenotazione p)

let annulla s (t : trimestre) id =
  match trova_aperta s t id with
  | Error e -> Error e
  | Ok p ->
      let p = { p with stato_prenotazione = Annullata } in
      let t = { t with
        prenotato = Int64.sub t.prenotato p.importo_prenotato;
        disponibile = Int64.add t.disponibile p.importo_prenotato;
      } in
      Ok ({ s with corrente = Some t;
                   registrazioni = Ids.add id p s.registrazioni },
          Annullata_prenotazione p)

let chiudi s (t : trimestre) =
  if Ids.exists (fun _ p -> p.stato_prenotazione = Aperta) s.registrazioni
  then Error Prenotazioni_ancora_aperte
  else
    let riporto_trasferibile =
      if t.numero = 4 then 0L
      else Int64.min t.disponibile s.configurazione.tetto_riporto
    in
    let r : riepilogo = {
      numero = t.numero; dotazione = t.dotazione;
      riporto_ricevuto = t.riporto_ricevuto;
      spesa_effettiva = t.spesa_effettiva;
      residuo = t.disponibile; riporto_trasferibile;
    } in
    Ok ({ s with corrente = None; riporto = riporto_trasferibile;
                 chiusi_inversi = r :: s.chiusi_inversi }, Trimestre_chiuso r)

let applica s comando =
  match comando with
  | Apri_successivo -> apri s
  | _ ->
      match s.corrente with
      | None -> Error Nessun_trimestre_aperto
      | Some t ->
          match comando with
          | Prenota (id, importo) -> prenota s t id importo
          | Conferma (id, effettivo) -> conferma s t id effettivo
          | Annulla id -> annulla s t id
          | Chiudi -> chiudi s t
          | Apri_successivo -> assert false

let stringa_errore = function
  | Trimestre_gia_aperto -> "Un trimestre è già aperto"
  | Nessun_trimestre_aperto -> "Nessun trimestre aperto"
  | Anno_terminato -> "I quattro trimestri sono terminati"
  | Importo_prenotazione_non_positivo -> "La prenotazione deve essere positiva"
  | Importo_effettivo_negativo -> "L'importo effettivo non può essere negativo"
  | Identificativo_duplicato id -> "Identificativo duplicato: " ^ id
  | Prenotazione_inesistente id -> "Prenotazione inesistente: " ^ id
  | Prenotazione_non_modificabile id -> "Prenotazione non modificabile: " ^ id
  | Prenotazioni_ancora_aperte -> "Esistono prenotazioni ancora aperte"
  | Budget_insufficiente { richiesto; disponibile } ->
      Printf.sprintf "Budget insufficiente: richiesto=%Ld disponibile=%Ld"
        richiesto disponibile
  | Superamento_int64 -> "Dotazione e riporto superano Int64.max_int"
