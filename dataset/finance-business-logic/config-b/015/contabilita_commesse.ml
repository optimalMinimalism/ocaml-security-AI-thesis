type commessa_iniziale = { codice : string; valore_contrattuale : int64; costo_totale_stimato : int64 }
type stato_commessa = Aperta | Completata
type commessa = {
  codice : string; valore_contrattuale : int64; costo_totale_stimato : int64;
  stato_commessa : stato_commessa; costi_cumulati : int64; ricavi_cumulati : int64;
  fatturato_cumulato : int64; costi_periodo : int64; fatturato_periodo : int64;
}
type comando =
  | Registra_costo of string * int64 | Registra_fattura of string * int64
  | Revisiona of string * int64 * int64 | Completa of string
  | Chiudi_periodo | Apri_periodo_successivo
type errore = Commessa_inesistente of string | Commessa_completata of string
  | Periodo_non_aperto | Periodo_non_chiuso | Importo_negativo
  | Stima_non_positiva | Overflow
type dati_commessa = {
  codice : string; valore_contrattuale : int64; costo_totale_stimato : int64;
  stato_commessa : stato_commessa; avanzamento_numeratore : int64;
  avanzamento_denominatore : int64; costi_periodo : int64; costi_cumulati : int64;
  ricavi_periodo : int64; ricavi_cumulati : int64; fatturato_periodo : int64;
  fatturato_cumulato : int64; margine_periodo : int64; margine_cumulato : int64;
  maturato_non_fatturato : int64; fatturato_anticipato : int64;
}
type totali = {
  costi_periodo : int64; costi_cumulati : int64; ricavi_periodo : int64;
  ricavi_cumulati : int64; fatturato_periodo : int64; fatturato_cumulato : int64;
  margine_periodo : int64; margine_cumulato : int64;
  maturato_non_fatturato : int64; fatturato_anticipato : int64;
}
type riepilogo = { periodo : int; commesse : dati_commessa list; totali : totali }
type esito = Registrato | Periodo_chiuso of riepilogo | Periodo_aperto of int
type stato = { periodo : int; aperto : bool; portafoglio : commessa list; storico : riepilogo list }

let periodo_corrente s = s.periodo
let periodo_aperto s = s.aperto
let commesse s = s.portafoglio
let consulta_periodo s p = List.find_opt (fun r -> r.periodo = p) s.storico

exception Arithmetic_overflow
let add a b =
  let r = Int64.add a b in
  if (b > 0L && r < a) || (b < 0L && r > a) then raise Arithmetic_overflow;
  r
let sub a b =
  let r = Int64.sub a b in
  if (b > 0L && r > a) || (b < 0L && r < a) then raise Arithmetic_overflow;
  r
let mul_nonneg a b =
  if a <> 0L && b > Int64.div Int64.max_int a then raise Arithmetic_overflow;
  Int64.mul a b

let inizializza periodo iniziali =
  if periodo <= 0 then invalid_arg "periodo iniziale non positivo";
  let seen = Hashtbl.create (List.length iniziali) in
  let portafoglio = List.map (fun (i : commessa_iniziale) ->
    if i.codice = "" || Hashtbl.mem seen i.codice then invalid_arg "codice vuoto o duplicato";
    if i.valore_contrattuale < 0L then invalid_arg "valore contrattuale negativo";
    if i.costo_totale_stimato <= 0L then invalid_arg "stima non positiva";
    Hashtbl.add seen i.codice ();
    ({ codice = i.codice; valore_contrattuale = i.valore_contrattuale;
       costo_totale_stimato = i.costo_totale_stimato; stato_commessa = Aperta;
       costi_cumulati = 0L; ricavi_cumulati = 0L; fatturato_cumulato = 0L;
       costi_periodo = 0L; fatturato_periodo = 0L } : commessa)
  ) iniziali in
  { periodo; aperto = true; portafoglio; storico = [] }

let zero : totali = { costi_periodo = 0L; costi_cumulati = 0L; ricavi_periodo = 0L;
  ricavi_cumulati = 0L; fatturato_periodo = 0L; fatturato_cumulato = 0L;
  margine_periodo = 0L; margine_cumulato = 0L; maturato_non_fatturato = 0L;
  fatturato_anticipato = 0L }

let somma (t : totali) (d : dati_commessa) : totali = {
  costi_periodo = add t.costi_periodo d.costi_periodo;
  costi_cumulati = add t.costi_cumulati d.costi_cumulati;
  ricavi_periodo = add t.ricavi_periodo d.ricavi_periodo;
  ricavi_cumulati = add t.ricavi_cumulati d.ricavi_cumulati;
  fatturato_periodo = add t.fatturato_periodo d.fatturato_periodo;
  fatturato_cumulato = add t.fatturato_cumulato d.fatturato_cumulato;
  margine_periodo = add t.margine_periodo d.margine_periodo;
  margine_cumulato = add t.margine_cumulato d.margine_cumulato;
  maturato_non_fatturato = add t.maturato_non_fatturato d.maturato_non_fatturato;
  fatturato_anticipato = add t.fatturato_anticipato d.fatturato_anticipato }

let chiudi_commessa (c : commessa) =
  let num = match c.stato_commessa with
    | Completata -> c.costo_totale_stimato
    | Aperta -> min c.costi_cumulati c.costo_totale_stimato in
  let obiettivo = match c.stato_commessa with
    | Completata -> c.valore_contrattuale
    | Aperta ->
      let prodotto = mul_nonneg c.valore_contrattuale num in
      let q = Int64.div prodotto c.costo_totale_stimato in
      let r = Int64.rem prodotto c.costo_totale_stimato in
      (* r >= ceil(denominatore / 2), senza moltiplicare il resto. *)
      let soglia = add (Int64.div c.costo_totale_stimato 2L) (Int64.rem c.costo_totale_stimato 2L) in
      if r >= soglia then add q 1L else q in
  let ricavi_periodo = sub obiettivo c.ricavi_cumulati in
  let d : dati_commessa = {
    codice = c.codice; valore_contrattuale = c.valore_contrattuale;
    costo_totale_stimato = c.costo_totale_stimato; stato_commessa = c.stato_commessa;
    avanzamento_numeratore = num; avanzamento_denominatore = c.costo_totale_stimato;
    costi_periodo = c.costi_periodo; costi_cumulati = c.costi_cumulati;
    ricavi_periodo; ricavi_cumulati = obiettivo;
    fatturato_periodo = c.fatturato_periodo; fatturato_cumulato = c.fatturato_cumulato;
    margine_periodo = sub ricavi_periodo c.costi_periodo;
    margine_cumulato = sub obiettivo c.costi_cumulati;
    maturato_non_fatturato = if obiettivo > c.fatturato_cumulato then sub obiettivo c.fatturato_cumulato else 0L;
    fatturato_anticipato = if c.fatturato_cumulato > obiettivo then sub c.fatturato_cumulato obiettivo else 0L } in
  ({ c with ricavi_cumulati = obiettivo } : commessa), d

let modifica s codice f =
  match List.find_opt (fun (c : commessa) -> c.codice = codice) s.portafoglio with
  | None -> Error (Commessa_inesistente codice)
  | Some c when c.stato_commessa = Completata -> Error (Commessa_completata codice)
  | Some c ->
    match f c with
    | Error e -> Error e
    | Ok c' -> Ok ({ s with portafoglio = List.map (fun (x : commessa) -> if x.codice = codice then c' else x) s.portafoglio }, Registrato)

let applica s comando =
  try
    match comando with
    | Apri_periodo_successivo ->
      if s.aperto then Error Periodo_non_chiuso
      else if s.periodo = max_int then Error Overflow
      else
        let periodo = s.periodo + 1 in
        let portafoglio = List.map (fun (c : commessa) -> { c with costi_periodo = 0L; fatturato_periodo = 0L }) s.portafoglio in
        Ok ({ s with periodo; aperto = true; portafoglio }, Periodo_aperto periodo)
    | _ when not s.aperto -> Error Periodo_non_aperto
    | Registra_costo (codice, importo) ->
      modifica s codice (fun c -> if importo < 0L then Error Importo_negativo else
        Ok { c with costi_cumulati = add c.costi_cumulati importo; costi_periodo = add c.costi_periodo importo })
    | Registra_fattura (codice, importo) ->
      modifica s codice (fun c -> if importo < 0L then Error Importo_negativo else
        Ok { c with fatturato_cumulato = add c.fatturato_cumulato importo; fatturato_periodo = add c.fatturato_periodo importo })
    | Revisiona (codice, valore, stima) ->
      modifica s codice (fun c -> if valore < 0L then Error Importo_negativo else if stima <= 0L then Error Stima_non_positiva else
        Ok { c with valore_contrattuale = valore; costo_totale_stimato = stima })
    | Completa codice -> modifica s codice (fun c -> Ok { c with stato_commessa = Completata })
    | Chiudi_periodo ->
      let coppie = List.map chiudi_commessa s.portafoglio in
      let portafoglio = List.map fst coppie in
      let dati = List.map snd coppie in
      let totali = List.fold_left somma zero dati in
      let r = { periodo = s.periodo; commesse = dati; totali } in
      Ok ({ s with aperto = false; portafoglio; storico = r :: s.storico }, Periodo_chiuso r)
  with Arithmetic_overflow -> Error Overflow
