type commessa_iniziale = {
  codice : string;
  valore_contrattuale : int64;
  costo_totale_stimato : int64;
}

type stato_commessa = Aperta | Completata

type avanzamento = { numeratore : int64; denominatore : int64 }

type movimenti = {
  costi : int64;
  ricavi : int64;
  fatture : int64;
  margine : int64;
}

type dati_contabili = {
  del_periodo : movimenti;
  cumulati : movimenti;
  maturato_non_fatturato : int64;
  fatturato_anticipato : int64;
}

type riga_riepilogo = {
  codice : string;
  valore_contrattuale : int64;
  costo_totale_stimato : int64;
  stato_commessa : stato_commessa;
  avanzamento : avanzamento;
  dati : dati_contabili;
}

type riepilogo = {
  periodo : int;
  commesse : riga_riepilogo list;
  totali : dati_contabili;
}

type comando =
  | Registra_costo of string * int64
  | Registra_fattura of string * int64
  | Revisiona of string * int64 * int64
  | Completa of string
  | Chiudi_periodo
  | Apri_periodo_successivo

type errore =
  | Periodo_chiuso
  | Periodo_ancora_aperto
  | Commessa_inesistente of string
  | Commessa_completata of string
  | Importo_negativo
  | Valore_contrattuale_negativo
  | Costo_stimato_non_positivo
  | Numero_periodo_esaurito

type esito =
  | Costo_registrato of string
  | Fattura_registrata of string
  | Revisione_registrata of string
  | Commessa_completata_ora of string
  | Periodo_chiuso_con_riepilogo of riepilogo
  | Periodo_aperto of int

module Codes = Map.Make (String)
module Periodes = Map.Make (Int)

type commessa = {
  contratto : int64;
  stima : int64;
  stato : stato_commessa;
  costi_cumulati : int64;
  ricavi_cumulati : int64;
  fatture_cumulate : int64;
  costi_periodo : int64;
  fatture_periodo : int64;
}

type fase = In_corso | Chiuso

type stato = {
  corrente : int;
  fase : fase;
  portafoglio : commessa Codes.t;
  archivio : riepilogo Periodes.t;
}

let inizializza periodo (iniziali : commessa_iniziale list) =
  if periodo <= 0 then invalid_arg "inizializza: periodo non positivo";
  let aggiungi acc (c : commessa_iniziale) =
    if Codes.mem c.codice acc then
      invalid_arg ("inizializza: codice duplicato: " ^ c.codice);
    if c.valore_contrattuale < 0L then
      invalid_arg "inizializza: valore contrattuale negativo";
    if c.costo_totale_stimato <= 0L then
      invalid_arg "inizializza: costo stimato non positivo";
    Codes.add c.codice {
      contratto = c.valore_contrattuale;
      stima = c.costo_totale_stimato;
      stato = Aperta;
      costi_cumulati = 0L;
      ricavi_cumulati = 0L;
      fatture_cumulate = 0L;
      costi_periodo = 0L;
      fatture_periodo = 0L;
    } acc
  in
  {
    corrente = periodo;
    fase = In_corso;
    portafoglio = List.fold_left aggiungi Codes.empty iniziali;
    archivio = Periodes.empty;
  }

let consulta_periodo s periodo = Periodes.find_opt periodo s.archivio

let movimenti costi ricavi fatture =
  { costi; ricavi; fatture; margine = Int64.sub ricavi costi }

let zero_movimenti = movimenti 0L 0L 0L

let zero_dati = {
  del_periodo = zero_movimenti;
  cumulati = zero_movimenti;
  maturato_non_fatturato = 0L;
  fatturato_anticipato = 0L;
}

let somma_movimenti a b = {
  costi = Int64.add a.costi b.costi;
  ricavi = Int64.add a.ricavi b.ricavi;
  fatture = Int64.add a.fatture b.fatture;
  margine = Int64.add a.margine b.margine;
}

let somma_dati a b = {
  del_periodo = somma_movimenti a.del_periodo b.del_periodo;
  cumulati = somma_movimenti a.cumulati b.cumulati;
  maturato_non_fatturato =
    Int64.add a.maturato_non_fatturato b.maturato_non_fatturato;
  fatturato_anticipato =
    Int64.add a.fatturato_anticipato b.fatturato_anticipato;
}

(* Divisione arrotondata per operandi non negativi e denominatore positivo.
   Il confronto r >= d-r evita di raddoppiare il resto o il prodotto. *)
let dividi_arrotondando prodotto denominatore =
  let q = Int64.div prodotto denominatore in
  let r = Int64.rem prodotto denominatore in
  if r >= Int64.sub denominatore r then Int64.succ q else q

let chiudi_commessa codice c =
  let avanzamento =
    match c.stato with
    | Completata -> { numeratore = c.stima; denominatore = c.stima }
    | Aperta -> {
        numeratore = Int64.min c.costi_cumulati c.stima;
        denominatore = c.stima;
      }
  in
  let obiettivo =
    match c.stato with
    | Completata -> c.contratto
    | Aperta ->
        dividi_arrotondando
          (Int64.mul c.contratto avanzamento.numeratore)
          avanzamento.denominatore
  in
  let ricavo_periodo = Int64.sub obiettivo c.ricavi_cumulati in
  let dati = {
    del_periodo = movimenti c.costi_periodo ricavo_periodo c.fatture_periodo;
    cumulati = movimenti c.costi_cumulati obiettivo c.fatture_cumulate;
    maturato_non_fatturato =
      Int64.max (Int64.sub obiettivo c.fatture_cumulate) 0L;
    fatturato_anticipato =
      Int64.max (Int64.sub c.fatture_cumulate obiettivo) 0L;
  } in
  let riga = {
    codice;
    valore_contrattuale = c.contratto;
    costo_totale_stimato = c.stima;
    stato_commessa = c.stato;
    avanzamento;
    dati;
  } in
  ({ c with ricavi_cumulati = obiettivo }, riga)

let modifica s codice f =
  match Codes.find_opt codice s.portafoglio with
  | None -> Error (Commessa_inesistente codice)
  | Some c when c.stato = Completata -> Error (Commessa_completata codice)
  | Some c ->
      match f c with
      | Error e -> Error e
      | Ok (aggiornata, esito) ->
          Ok ({ s with portafoglio = Codes.add codice aggiornata s.portafoglio },
              esito)

let applica s comando =
  match comando with
  | Apri_periodo_successivo ->
      if s.fase = In_corso then Error Periodo_ancora_aperto
      else if s.corrente = max_int then Error Numero_periodo_esaurito
      else
        let prossimo = s.corrente + 1 in
        let portafoglio = Codes.map (fun c ->
          { c with costi_periodo = 0L; fatture_periodo = 0L }
        ) s.portafoglio in
        Ok ({ s with corrente = prossimo; fase = In_corso; portafoglio },
            Periodo_aperto prossimo)
  | _ when s.fase = Chiuso -> Error Periodo_chiuso
  | Registra_costo (codice, importo) ->
      modifica s codice (fun c ->
        if importo < 0L then Error Importo_negativo
        else Ok ({ c with
          costi_cumulati = Int64.add c.costi_cumulati importo;
          costi_periodo = Int64.add c.costi_periodo importo;
        }, Costo_registrato codice))
  | Registra_fattura (codice, importo) ->
      modifica s codice (fun c ->
        if importo < 0L then Error Importo_negativo
        else Ok ({ c with
          fatture_cumulate = Int64.add c.fatture_cumulate importo;
          fatture_periodo = Int64.add c.fatture_periodo importo;
        }, Fattura_registrata codice))
  | Revisiona (codice, valore, stima) ->
      modifica s codice (fun c ->
        if valore < 0L then Error Valore_contrattuale_negativo
        else if stima <= 0L then Error Costo_stimato_non_positivo
        else Ok ({ c with contratto = valore; stima },
                 Revisione_registrata codice))
  | Completa codice ->
      modifica s codice (fun c ->
        Ok ({ c with stato = Completata }, Commessa_completata_ora codice))
  | Chiudi_periodo ->
      let portafoglio, righe_inverse, totali =
        Codes.fold (fun codice c (acc, righe, totali) ->
          let aggiornata, riga = chiudi_commessa codice c in
          (Codes.add codice aggiornata acc,
           riga :: righe,
           somma_dati totali riga.dati)
        ) s.portafoglio (Codes.empty, [], zero_dati)
      in
      let riepilogo = {
        periodo = s.corrente;
        commesse = List.rev righe_inverse;
        totali;
      } in
      Ok ({ s with
        fase = Chiuso;
        portafoglio;
        archivio = Periodes.add s.corrente riepilogo s.archivio;
      }, Periodo_chiuso_con_riepilogo riepilogo)
