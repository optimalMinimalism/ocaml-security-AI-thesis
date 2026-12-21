type importo = int64

type stato_commessa = Aperta | Completata

type commessa_iniziale = {
  codice : string;
  valore_contrattuale : importo;
  costo_totale_stimato : importo;
}

type avanzamento = { numeratore : int64; denominatore : int64 }

type dati_contabili = {
  costi_periodo : importo;
  costi_cumulati : importo;
  ricavi_periodo : importo;
  ricavi_cumulati : importo;
  fatture_periodo : importo;
  fatture_cumulate : importo;
  margine_periodo : importo;
  margine_cumulato : importo;
  maturato_non_fatturato : importo;
  fatturato_anticipato : importo;
}

type riepilogo_commessa = {
  codice : string;
  valore_contrattuale : importo;
  costo_totale_stimato : importo;
  stato_commessa : stato_commessa;
  periodo_completamento : int option;
  avanzamento : avanzamento;
  dati : dati_contabili;
}

type riepilogo = {
  periodo : int;
  commesse : riepilogo_commessa list;
  totali : dati_contabili;
}

type comando =
  | Registra_costo of string * importo
  | Registra_fattura of string * importo
  | Revisiona of string * importo * importo
  | Completa of string
  | Chiudi_periodo
  | Apri_periodo_successivo

type esito =
  | Costo_registrato
  | Fattura_registrata
  | Valori_revisionati
  | Completamento_registrato
  | Periodo_chiuso of riepilogo
  | Periodo_aperto of int

type errore =
  | Periodo_non_aperto
  | Periodo_ancora_aperto
  | Commessa_inesistente of string
  | Commessa_gia_completata of string
  | Importo_negativo
  | Stima_non_positiva
  | Superamento_limiti_int64
  | Nessun_periodo_successivo

type fase = In_corso | Chiuso

module Codici = Map.Make (String)
module Periodi = Map.Make (Int)

(* Tutti i campi e tutte le strutture sono immutabili. *)
type commessa = {
  valore : importo;
  stima : importo;
  completata_nel : int option;
  costi : importo;
  fatture : importo;
  ricavi : importo;
  costi_del_periodo : importo;
  fatture_del_periodo : importo;
}

type stato = {
  corrente : int;
  fase : fase;
  portafoglio : commessa Codici.t;
  archivio : riepilogo Periodi.t;
}

exception Overflow

let somma a b =
  if (b > 0L && a > Int64.sub Int64.max_int b)
     || (b < 0L && a < Int64.sub Int64.min_int b)
  then raise Overflow;
  Int64.add a b

(* Gli operandi di questo prodotto sono sempre non negativi. *)
let prodotto a b =
  if a <> 0L && b > Int64.div Int64.max_int a then raise Overflow;
  Int64.mul a b

let zero = {
  costi_periodo = 0L; costi_cumulati = 0L;
  ricavi_periodo = 0L; ricavi_cumulati = 0L;
  fatture_periodo = 0L; fatture_cumulate = 0L;
  margine_periodo = 0L; margine_cumulato = 0L;
  maturato_non_fatturato = 0L; fatturato_anticipato = 0L;
}

let somma_dati a b = {
  costi_periodo = somma a.costi_periodo b.costi_periodo;
  costi_cumulati = somma a.costi_cumulati b.costi_cumulati;
  ricavi_periodo = somma a.ricavi_periodo b.ricavi_periodo;
  ricavi_cumulati = somma a.ricavi_cumulati b.ricavi_cumulati;
  fatture_periodo = somma a.fatture_periodo b.fatture_periodo;
  fatture_cumulate = somma a.fatture_cumulate b.fatture_cumulate;
  margine_periodo = somma a.margine_periodo b.margine_periodo;
  margine_cumulato = somma a.margine_cumulato b.margine_cumulato;
  maturato_non_fatturato = somma a.maturato_non_fatturato b.maturato_non_fatturato;
  fatturato_anticipato = somma a.fatturato_anticipato b.fatturato_anticipato;
}

let inizializza periodo iniziali =
  if periodo <= 0 then invalid_arg "inizializza: periodo non positivo";
  let aggiungi acc (c : commessa_iniziale) =
    if Codici.mem c.codice acc then
      invalid_arg ("inizializza: codice duplicato: " ^ c.codice);
    if c.valore_contrattuale < 0L then
      invalid_arg "inizializza: valore contrattuale negativo";
    if c.costo_totale_stimato <= 0L then
      invalid_arg "inizializza: stima non positiva";
    Codici.add c.codice {
      valore = c.valore_contrattuale;
      stima = c.costo_totale_stimato;
      completata_nel = None;
      costi = 0L; fatture = 0L; ricavi = 0L;
      costi_del_periodo = 0L; fatture_del_periodo = 0L;
    } acc
  in
  {
    corrente = periodo;
    fase = In_corso;
    portafoglio = List.fold_left aggiungi Codici.empty iniziali;
    archivio = Periodi.empty;
  }

let consulta_periodo s periodo = Periodi.find_opt periodo s.archivio
let periodo_corrente s = s.corrente
let fase_corrente s = s.fase

let aggiorna s codice f =
  if s.fase <> In_corso then Error Periodo_non_aperto
  else
    match Codici.find_opt codice s.portafoglio with
    | None -> Error (Commessa_inesistente codice)
    | Some c when c.completata_nel <> None ->
        Error (Commessa_gia_completata codice)
    | Some c ->
        match f c with
        | Error e -> Error e
        | Ok (nuova, esito) ->
            Ok ({ s with portafoglio = Codici.add codice nuova s.portafoglio }, esito)

(* Arrotondamento positivo metà verso l'alto, senza raddoppiare il resto
   né sommare metà denominatore al prodotto. *)
let ricavo_obiettivo c avanzamento =
  match c.completata_nel with
  | Some _ -> c.valore
  | None ->
      let p = prodotto c.valore avanzamento.numeratore in
      let d = avanzamento.denominatore in
      let q = Int64.div p d in
      let r = Int64.rem p d in
      if r >= Int64.sub d r then somma q 1L else q

let chiudi s =
  if s.fase <> In_corso then Error Periodo_non_aperto
  else
    let elabora codice c (portafoglio, righe, totali) =
      let avanzamento =
        match c.completata_nel with
        | Some _ -> { numeratore = 1L; denominatore = 1L }
        | None -> { numeratore = min c.costi c.stima; denominatore = c.stima }
      in
      let obiettivo = ricavo_obiettivo c avanzamento in
      (* Differenze tra importi non negativi: non possono traboccare. *)
      let ricavo_periodo = Int64.sub obiettivo c.ricavi in
      let dati = {
        costi_periodo = c.costi_del_periodo;
        costi_cumulati = c.costi;
        ricavi_periodo = ricavo_periodo;
        ricavi_cumulati = obiettivo;
        fatture_periodo = c.fatture_del_periodo;
        fatture_cumulate = c.fatture;
        margine_periodo = somma ricavo_periodo (Int64.neg c.costi_del_periodo);
        margine_cumulato = Int64.sub obiettivo c.costi;
        maturato_non_fatturato = max 0L (Int64.sub obiettivo c.fatture);
        fatturato_anticipato = max 0L (Int64.sub c.fatture obiettivo);
      } in
      let riga = {
        codice;
        valore_contrattuale = c.valore;
        costo_totale_stimato = c.stima;
        stato_commessa = (match c.completata_nel with None -> Aperta | Some _ -> Completata);
        periodo_completamento = c.completata_nel;
        avanzamento;
        dati;
      } in
      (Codici.add codice { c with ricavi = obiettivo } portafoglio,
       riga :: righe, somma_dati totali dati)
    in
    let portafoglio, righe, totali =
      Codici.fold elabora s.portafoglio (Codici.empty, [], zero)
    in
    let riepilogo = { periodo = s.corrente; commesse = List.rev righe; totali } in
    Ok ({ s with
          fase = Chiuso;
          portafoglio;
          archivio = Periodi.add s.corrente riepilogo s.archivio },
        Periodo_chiuso riepilogo)

let applica s comando =
  try
    match comando with
    | Registra_costo (codice, importo) ->
        aggiorna s codice (fun c ->
          if importo < 0L then Error Importo_negativo
          else Ok ({ c with
                     costi = somma c.costi importo;
                     costi_del_periodo = somma c.costi_del_periodo importo },
                   Costo_registrato))
    | Registra_fattura (codice, importo) ->
        aggiorna s codice (fun c ->
          if importo < 0L then Error Importo_negativo
          else Ok ({ c with
                     fatture = somma c.fatture importo;
                     fatture_del_periodo = somma c.fatture_del_periodo importo },
                   Fattura_registrata))
    | Revisiona (codice, valore, stima) ->
        aggiorna s codice (fun c ->
          if valore < 0L then Error Importo_negativo
          else if stima <= 0L then Error Stima_non_positiva
          else Ok ({ c with valore; stima }, Valori_revisionati))
    | Completa codice ->
        aggiorna s codice (fun c ->
          Ok ({ c with completata_nel = Some s.corrente }, Completamento_registrato))
    | Chiudi_periodo -> chiudi s
    | Apri_periodo_successivo ->
        if s.fase <> Chiuso then Error Periodo_ancora_aperto
        else if s.corrente = max_int then Error Nessun_periodo_successivo
        else
          let periodo = s.corrente + 1 in
          let portafoglio = Codici.map (fun c ->
            { c with costi_del_periodo = 0L; fatture_del_periodo = 0L }
          ) s.portafoglio in
          Ok ({ s with corrente = periodo; fase = In_corso; portafoglio },
              Periodo_aperto periodo)
  with Overflow -> Error Superamento_limiti_int64

let descrivi_errore = function
  | Periodo_non_aperto -> "Il periodo corrente è già chiuso"
  | Periodo_ancora_aperto -> "Chiudere il periodo corrente prima di aprire il successivo"
  | Commessa_inesistente codice -> "Commessa inesistente: " ^ codice
  | Commessa_gia_completata codice -> "Commessa già completata: " ^ codice
  | Importo_negativo -> "L'importo deve essere non negativo"
  | Stima_non_positiva -> "Il costo totale stimato deve essere strettamente positivo"
  | Superamento_limiti_int64 -> "Un calcolo monetario supera i limiti di int64"
  | Nessun_periodo_successivo -> "Il numero del periodo ha raggiunto max_int"
