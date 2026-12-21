type commessa_iniziale = {
  codice : string;
  valore_contrattuale : int64;
  costo_totale_stimato : int64;
}

type fase_commessa = Aperta | Completata

type commessa = {
  codice : string;
  valore_contrattuale : int64;
  costo_totale_stimato : int64;
  fase : fase_commessa;
  costi_cumulati : int64;
  ricavi_cumulati : int64;
  fatturato_cumulato : int64;
  costi_periodo : int64;
  fatturato_periodo : int64;
  completata_nel_periodo : bool;
}

type comando =
  | Registra_costo of string * int64
  | Registra_fattura of string * int64
  | Revisiona of string * int64 * int64
  | Completa of string
  | Chiudi_periodo
  | Apri_periodo_successivo

type errore =
  | Periodo_non_aperto
  | Periodo_non_chiuso
  | Commessa_inesistente of string
  | Commessa_completata of string
  | Importo_negativo
  | Costo_stimato_non_valido
  | Limite_numerico

type dati_commessa = {
  codice : string;
  valore_contrattuale : int64;
  costo_totale_stimato : int64;
  fase : fase_commessa;
  avanzamento_numeratore : int64;
  avanzamento_denominatore : int64;
  costi_periodo : int64;
  ricavi_periodo : int64;
  fatturato_periodo : int64;
  costi_cumulati : int64;
  ricavi_cumulati : int64;
  fatturato_cumulato : int64;
  margine_periodo : int64;
  margine_cumulato : int64;
  maturato_non_fatturato : int64;
  fatturato_anticipato : int64;
}

type totali = {
  costi_periodo : int64;
  ricavi_periodo : int64;
  fatturato_periodo : int64;
  costi_cumulati : int64;
  ricavi_cumulati : int64;
  fatturato_cumulato : int64;
  margine_periodo : int64;
  margine_cumulato : int64;
  maturato_non_fatturato : int64;
  fatturato_anticipato : int64;
}

type riepilogo = { periodo : int; commesse : dati_commessa list; totali : totali }
type fase_periodo = In_corso | Chiuso
type stato = { periodo : int; fase_periodo : fase_periodo; commesse : commessa list; storici : riepilogo list }
type esito = Registrato | Periodo_chiuso of riepilogo | Periodo_aperto of int

exception Overflow

let add a b =
  if (b > 0L && a > Int64.sub Int64.max_int b) ||
     (b < 0L && a < Int64.sub Int64.min_int b)
  then raise Overflow else Int64.add a b

let sub a b =
  if (b > 0L && a < Int64.add Int64.min_int b) ||
     (b < 0L && a > Int64.add Int64.max_int b)
  then raise Overflow else Int64.sub a b

let inizializza periodo iniziali =
  if periodo <= 0 then invalid_arg "periodo iniziale non positivo";
  let rec costruisci visti = function
    | [] -> []
    | (i : commessa_iniziale) :: resto ->
        if List.mem i.codice visti then invalid_arg "codice duplicato";
        if i.valore_contrattuale < 0L || i.costo_totale_stimato <= 0L then
          invalid_arg "valori iniziali non validi";
        let c : commessa = { codice = i.codice; valore_contrattuale = i.valore_contrattuale;
          costo_totale_stimato = i.costo_totale_stimato; fase = Aperta;
          costi_cumulati = 0L; ricavi_cumulati = 0L; fatturato_cumulato = 0L;
          costi_periodo = 0L; fatturato_periodo = 0L; completata_nel_periodo = false } in
        c :: costruisci (i.codice :: visti) resto
  in
  { periodo; fase_periodo = In_corso; commesse = costruisci [] iniziali; storici = [] }

let arrotonda valore numeratore denominatore =
  if numeratore <> 0L && valore > Int64.div Int64.max_int numeratore then raise Overflow;
  let prodotto = Int64.mul valore numeratore in
  let q = Int64.div prodotto denominatore and r = Int64.rem prodotto denominatore in
  if r >= Int64.sub denominatore r then add q 1L else q

let zero : totali = { costi_periodo = 0L; ricavi_periodo = 0L; fatturato_periodo = 0L;
  costi_cumulati = 0L; ricavi_cumulati = 0L; fatturato_cumulato = 0L;
  margine_periodo = 0L; margine_cumulato = 0L; maturato_non_fatturato = 0L; fatturato_anticipato = 0L }

let somma (t : totali) (d : dati_commessa) : totali = {
  costi_periodo = add t.costi_periodo d.costi_periodo;
  ricavi_periodo = add t.ricavi_periodo d.ricavi_periodo;
  fatturato_periodo = add t.fatturato_periodo d.fatturato_periodo;
  costi_cumulati = add t.costi_cumulati d.costi_cumulati;
  ricavi_cumulati = add t.ricavi_cumulati d.ricavi_cumulati;
  fatturato_cumulato = add t.fatturato_cumulato d.fatturato_cumulato;
  margine_periodo = add t.margine_periodo d.margine_periodo;
  margine_cumulato = add t.margine_cumulato d.margine_cumulato;
  maturato_non_fatturato = add t.maturato_non_fatturato d.maturato_non_fatturato;
  fatturato_anticipato = add t.fatturato_anticipato d.fatturato_anticipato;
}

let chiudi_commessa (c : commessa) =
  let n = if c.fase = Completata then c.costo_totale_stimato else min c.costi_cumulati c.costo_totale_stimato in
  let obiettivo = if c.fase = Completata then c.valore_contrattuale
    else arrotonda c.valore_contrattuale n c.costo_totale_stimato in
  let ricavi_periodo = sub obiettivo c.ricavi_cumulati in
  let d : dati_commessa = { codice = c.codice; valore_contrattuale = c.valore_contrattuale;
    costo_totale_stimato = c.costo_totale_stimato; fase = c.fase;
    avanzamento_numeratore = n; avanzamento_denominatore = c.costo_totale_stimato;
    costi_periodo = c.costi_periodo; ricavi_periodo; fatturato_periodo = c.fatturato_periodo;
    costi_cumulati = c.costi_cumulati; ricavi_cumulati = obiettivo;
    fatturato_cumulato = c.fatturato_cumulato;
    margine_periodo = sub ricavi_periodo c.costi_periodo;
    margine_cumulato = sub obiettivo c.costi_cumulati;
    maturato_non_fatturato = if obiettivo > c.fatturato_cumulato then sub obiettivo c.fatturato_cumulato else 0L;
    fatturato_anticipato = if c.fatturato_cumulato > obiettivo then sub c.fatturato_cumulato obiettivo else 0L } in
  ({ c with ricavi_cumulati = obiettivo }, d)

let consulta_periodo s periodo = List.find_opt (fun (r : riepilogo) -> r.periodo = periodo) s.storici

let applica s comando =
  try
    match comando with
    | Apri_periodo_successivo ->
        if s.fase_periodo <> Chiuso then Error Periodo_non_chiuso
        else if s.periodo = max_int then Error Limite_numerico
        else
          let periodo = s.periodo + 1 in
          let commesse = List.map (fun (c : commessa) -> { c with costi_periodo = 0L; fatturato_periodo = 0L; completata_nel_periodo = false }) s.commesse in
          Ok ({ s with periodo; fase_periodo = In_corso; commesse }, Periodo_aperto periodo)
    | Chiudi_periodo ->
        if s.fase_periodo <> In_corso then Error Periodo_non_aperto
        else
          let coppie = List.map chiudi_commessa s.commesse in
          let commesse, dati = List.split coppie in
          let totali = List.fold_left somma zero dati in
          let r = { periodo = s.periodo; commesse = dati; totali } in
          Ok ({ s with commesse; fase_periodo = Chiuso; storici = r :: s.storici }, Periodo_chiuso r)
    | (Registra_costo (codice, _) | Registra_fattura (codice, _) | Revisiona (codice, _, _) | Completa codice) as cmd ->
        if s.fase_periodo <> In_corso then Error Periodo_non_aperto
        else match List.find_opt (fun (c : commessa) -> c.codice = codice) s.commesse with
        | None -> Error (Commessa_inesistente codice)
        | Some c when c.fase = Completata -> Error (Commessa_completata codice)
        | Some c ->
            let aggiornamento = match cmd with
              | Registra_costo (_, x) when x < 0L -> Error Importo_negativo
              | Registra_costo (_, x) -> Ok { c with costi_cumulati = add c.costi_cumulati x; costi_periodo = add c.costi_periodo x }
              | Registra_fattura (_, x) when x < 0L -> Error Importo_negativo
              | Registra_fattura (_, x) -> Ok { c with fatturato_cumulato = add c.fatturato_cumulato x; fatturato_periodo = add c.fatturato_periodo x }
              | Revisiona (_, v, _) when v < 0L -> Error Importo_negativo
              | Revisiona (_, _, costo) when costo <= 0L -> Error Costo_stimato_non_valido
              | Revisiona (_, v, costo) -> Ok { c with valore_contrattuale = v; costo_totale_stimato = costo }
              | Completa _ -> Ok { c with fase = Completata; completata_nel_periodo = true }
              | _ -> assert false
            in
            match aggiornamento with
            | Error e -> Error e
            | Ok c' -> Ok ({ s with commesse = List.map (fun (x : commessa) -> if x.codice = codice then c' else x) s.commesse }, Registrato)
  with Overflow -> Error Limite_numerico
