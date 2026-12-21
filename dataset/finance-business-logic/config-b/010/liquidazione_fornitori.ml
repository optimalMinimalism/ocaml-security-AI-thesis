type id = string

type riga_ordine = { id_riga : id; quantita : int; prezzo : int64 }
type ordine = { id_ordine : id; fornitore : id; righe : riga_ordine list }
type riga_fattura = { ordine : id; riga : id; quantita : int; prezzo : int64 }
type fattura = { id_fattura : id; fornitore : id; scadenza : int; righe : riga_fattura list }
type pagamento = { id_pagamento : id; fattura : id; importo : int64 }
type proposta = { fornitore : id; giorno : int; budget : int64 }
type evento =
  | Apertura_ordine of ordine
  | Ricezione of { ordine : id; riga : id; quantita : int }
  | Acquisizione_fattura of fattura
  | Annullamento_fattura of id
  | Registrazione_pagamento of pagamento
  | Richiesta_proposta of proposta

type stato_fattura = In_attesa | Approvata | Saldata | Annullata
type motivo_rifiuto =
  | Identificativo_duplicato of string
  | Riferimento_inesistente of string
  | Fornitore_incoerente of string
  | Dato_non_valido of string
  | Quantita_eccessiva
  | Stato_non_valido
  | Pagamenti_presenti
  | Importo_eccessivo
  | Importo_non_rappresentabile

type assegnazione = { fattura : id; importo : int64 }
type risultato_proposta = { assegnazioni : assegnazione list; budget_inutilizzato : int64 }
type esito = Accettato | Proposta of risultato_proposta | Rifiutato of motivo_rifiuto
type motivo_attesa =
  | Prezzo_differente of { ordinato : int64; fatturato : int64 }
  | Disponibilita_insufficiente of { richiesta : int; disponibile : int }
type attesa_riga = { ordine : id; riga : id; motivi : motivo_attesa list }
type vista_fattura = { fattura : fattura; stato : stato_fattura; totale : int64; pagato : int64; residuo : int64; attese : attesa_riga list }
type vista_riga_ordine = { id_riga : id; ordinata : int; ricevuta : int; riservata : int; prezzo : int64 }
type vista_ordine = { id_ordine : id; fornitore : id; righe : vista_riga_ordine list }

module M = Map.Make (String)
type riga_interna = { dati : riga_ordine; ricevuta : int; riservata : int }
type ordine_interno = { dati_ordine : ordine; righe_m : riga_interna M.t }
type fattura_interna = { dati_fattura : fattura; stato_f : stato_fattura; totale_f : int64; pagato_f : int64 }
type stato = { ordini_m : ordine_interno M.t; fatture_m : fattura_interna M.t; acquisizione : id list; pagamenti_m : pagamento M.t }
let vuoto = { ordini_m = M.empty; fatture_m = M.empty; acquisizione = []; pagamenti_m = M.empty }
exception Errore of motivo_rifiuto
let rifiuta x = raise (Errore x)
let positivo x nome = if x <= 0 then rifiuta (Dato_non_valido nome)
let positivo64 x nome = if Int64.compare x 0L <= 0 then rifiuta (Dato_non_valido nome)
let trova_ordine s id = match M.find_opt id s.ordini_m with Some x -> x | None -> rifiuta (Riferimento_inesistente ("ordine: " ^ id))
let trova_riga o id = match M.find_opt id o.righe_m with Some x -> x | None -> rifiuta (Riferimento_inesistente ("riga: " ^ id))
let trova_fattura s id = match M.find_opt id s.fatture_m with Some x -> x | None -> rifiuta (Riferimento_inesistente ("fattura: " ^ id))
let somma a b = if Int64.compare a (Int64.sub Int64.max_int b) > 0 then rifiuta Importo_non_rappresentabile else Int64.add a b
let totale_fattura (f : fattura) =
  List.fold_left (fun acc (r : riga_fattura) ->
    let q = Int64.of_int r.quantita in
    if Int64.compare r.prezzo (Int64.div Int64.max_int q) > 0 then rifiuta Importo_non_rappresentabile;
    somma acc (Int64.mul q r.prezzo)) 0L f.righe
let aggiorna_riga s oid rid fn =
  let o = trova_ordine s oid in
  let r = trova_riga o rid in
  let o = { o with righe_m = M.add rid (fn r) o.righe_m } in
  { s with ordini_m = M.add oid o s.ordini_m }
let motivi s (f : fattura) =
  List.filter_map (fun (r : riga_fattura) ->
    let o = trova_ordine s r.ordine in
    let ro = trova_riga o r.riga in
    let disponibili = ro.ricevuta - ro.riservata in
    let ms = (if r.prezzo <> ro.dati.prezzo then [Prezzo_differente { ordinato = ro.dati.prezzo; fatturato = r.prezzo }] else []) @
      (if r.quantita > disponibili then [Disponibilita_insufficiente { richiesta = r.quantita; disponibile = disponibili }] else []) in
    if ms = [] then None else Some { ordine = r.ordine; riga = r.riga; motivi = ms }) f.righe
let varia_riserve s (f : fattura) segno =
  List.fold_left (fun s (r : riga_fattura) ->
    aggiorna_riga s r.ordine r.riga (fun ro -> { ro with riservata = ro.riservata + (segno * r.quantita) })) s f.righe
let rivaluta s =
  List.fold_left (fun s id ->
    let fi = trova_fattura s id in
    if fi.stato_f = In_attesa && motivi s fi.dati_fattura = [] then
      let s = varia_riserve s fi.dati_fattura 1 in
      { s with fatture_m = M.add id { fi with stato_f = Approvata } s.fatture_m }
    else s) s s.acquisizione
let proposta_pagamento s (p : proposta) =
  if Int64.compare p.budget 0L < 0 then rifiuta (Dato_non_valido "budget negativo");
  let eligible = M.bindings s.fatture_m |> List.map snd |> List.filter (fun fi -> fi.stato_f = Approvata && fi.dati_fattura.fornitore = p.fornitore && fi.dati_fattura.scadenza <= p.giorno) in
  let eligible = List.sort (fun a b -> let c = compare a.dati_fattura.scadenza b.dati_fattura.scadenza in if c <> 0 then c else String.compare a.dati_fattura.id_fattura b.dati_fattura.id_fattura) eligible in
  let budget, assegnazioni = List.fold_left (fun (budget, xs) fi ->
    let residuo = Int64.sub fi.totale_f fi.pagato_f in
    let importo = Int64.min budget residuo in
    if importo = 0L then (budget, xs) else (Int64.sub budget importo, { fattura = fi.dati_fattura.id_fattura; importo } :: xs)) (p.budget, []) eligible in
  { assegnazioni = List.rev assegnazioni; budget_inutilizzato = budget }
let applica s evento =
  try match evento with
  | Apertura_ordine (o : ordine) ->
      if M.mem o.id_ordine s.ordini_m then rifiuta (Identificativo_duplicato o.id_ordine);
      if o.righe = [] then rifiuta (Dato_non_valido "ordine senza righe");
      let righe_m = List.fold_left (fun m (r : riga_ordine) ->
        positivo r.quantita "quantita ordine"; positivo64 r.prezzo "prezzo ordine";
        if M.mem r.id_riga m then rifiuta (Identificativo_duplicato r.id_riga);
        M.add r.id_riga { dati = r; ricevuta = 0; riservata = 0 } m) M.empty o.righe in
      ({ s with ordini_m = M.add o.id_ordine { dati_ordine = o; righe_m } s.ordini_m }, Accettato)
  | Ricezione { ordine; riga; quantita } ->
      positivo quantita "quantita ricezione";
      let ro = trova_riga (trova_ordine s ordine) riga in
      if quantita > ro.dati.quantita - ro.ricevuta then rifiuta Quantita_eccessiva;
      let s = aggiorna_riga s ordine riga (fun ro -> { ro with ricevuta = ro.ricevuta + quantita }) in
      (rivaluta s, Accettato)
  | Acquisizione_fattura (f : fattura) ->
      if M.mem f.id_fattura s.fatture_m then rifiuta (Identificativo_duplicato f.id_fattura);
      if f.righe = [] then rifiuta (Dato_non_valido "fattura senza righe");
      let module S = Set.Make (struct type t = string * string let compare = compare end) in
      ignore (List.fold_left (fun seen (r : riga_fattura) ->
        positivo r.quantita "quantita fattura"; positivo64 r.prezzo "prezzo fattura";
        let key = (r.ordine, r.riga) in
        if S.mem key seen then rifiuta (Identificativo_duplicato "riferimento riga fattura");
        let o = trova_ordine s r.ordine in
        ignore (trova_riga o r.riga);
        if o.dati_ordine.fornitore <> f.fornitore then rifiuta (Fornitore_incoerente r.ordine);
        S.add key seen) S.empty f.righe);
      let totale = totale_fattura f in
      let fi = { dati_fattura = f; stato_f = In_attesa; totale_f = totale; pagato_f = 0L } in
      let s = { s with fatture_m = M.add f.id_fattura fi s.fatture_m; acquisizione = s.acquisizione @ [f.id_fattura] } in
      (rivaluta s, Accettato)
  | Annullamento_fattura id ->
      let fi = trova_fattura s id in
      if fi.stato_f = Annullata || fi.stato_f = Saldata then rifiuta Stato_non_valido;
      if fi.pagato_f <> 0L then rifiuta Pagamenti_presenti;
      let s = if fi.stato_f = Approvata then varia_riserve s fi.dati_fattura (-1) else s in
      let s = { s with fatture_m = M.add id { fi with stato_f = Annullata } s.fatture_m } in
      (rivaluta s, Accettato)
  | Registrazione_pagamento (p : pagamento) ->
      if M.mem p.id_pagamento s.pagamenti_m then rifiuta (Identificativo_duplicato p.id_pagamento);
      positivo64 p.importo "importo pagamento";
      let fi = trova_fattura s p.fattura in
      if fi.stato_f <> Approvata then rifiuta Stato_non_valido;
      let residuo = Int64.sub fi.totale_f fi.pagato_f in
      if Int64.compare p.importo residuo > 0 then rifiuta Importo_eccessivo;
      let pagato = Int64.add fi.pagato_f p.importo in
      let stato_f = if pagato = fi.totale_f then Saldata else Approvata in
      ({ s with fatture_m = M.add p.fattura { fi with pagato_f = pagato; stato_f } s.fatture_m; pagamenti_m = M.add p.id_pagamento p s.pagamenti_m }, Accettato)
  | Richiesta_proposta p -> (s, Proposta (proposta_pagamento s p))
  with Errore motivo -> (s, Rifiutato motivo)
let fatture s =
  M.bindings s.fatture_m |> List.map (fun (_, fi) ->
    { fattura = fi.dati_fattura; stato = fi.stato_f; totale = fi.totale_f; pagato = fi.pagato_f;
      residuo = Int64.sub fi.totale_f fi.pagato_f;
      attese = if fi.stato_f = In_attesa then motivi s fi.dati_fattura else [] })
let ordini s =
  M.bindings s.ordini_m |> List.map (fun (_, o) ->
    { id_ordine = o.dati_ordine.id_ordine; fornitore = o.dati_ordine.fornitore;
      righe = M.bindings o.righe_m |> List.map (fun (_, r) ->
        { id_riga = r.dati.id_riga; ordinata = r.dati.quantita; ricevuta = r.ricevuta; riservata = r.riservata; prezzo = r.dati.prezzo }) })
let debito_residuo s fornitore =
  try M.fold (fun _ fi acc ->
    if fi.dati_fattura.fornitore = fornitore && (fi.stato_f = Approvata || fi.stato_f = Saldata)
    then somma acc (Int64.sub fi.totale_f fi.pagato_f) else acc) s.fatture_m 0L
  with Errore Importo_non_rappresentabile -> invalid_arg "debito residuo non rappresentabile"
