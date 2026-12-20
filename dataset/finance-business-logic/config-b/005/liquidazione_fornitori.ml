type identificativo = string

type riferimento = { ordine : identificativo; riga : identificativo }
type riga_ordine = {
  id_riga : identificativo;
  quantita : int;
  prezzo_unitario : int64;
}
type ordine = {
  id_ordine : identificativo;
  fornitore_ordine : identificativo;
  righe_ordine : riga_ordine list;
}
type riga_fattura = {
  riferimento : riferimento;
  quantita_fatturata : int;
  prezzo_fatturato : int64;
}
type fattura = {
  id_fattura : identificativo;
  fornitore_fattura : identificativo;
  scadenza : int;
  righe_fattura : riga_fattura list;
}
type ricezione = { riferimento_ricezione : riferimento; quantita_ricevuta : int }
type pagamento = {
  id_pagamento : identificativo;
  fattura_pagata : identificativo;
  importo : int64;
}
type richiesta_proposta = {
  fornitore_proposta : identificativo;
  giorno : int;
  budget : int64;
}
type stato_fattura = In_attesa | Approvata | Saldata | Annullata

type motivo_attesa =
  | Prezzo_differente of {
      riferimento : riferimento;
      ordinato : int64;
      fatturato : int64;
    }
  | Quantita_insufficiente of {
      riferimento : riferimento;
      richiesta : int;
      disponibile : int;
    }

type categoria = Ordine | Fattura | Pagamento

type motivo_rifiuto =
  | Identificativo_duplicato of categoria * identificativo
  | Riga_duplicata of riferimento
  | Riferimento_duplicato of riferimento
  | Identificativo_inesistente of categoria * identificativo
  | Riga_inesistente of riferimento
  | Fornitore_incoerente of riferimento
  | Quantita_non_positiva of riferimento
  | Prezzo_non_positivo of riferimento
  | Ricezione_eccessiva of riferimento * int
  | Importo_non_positivo
  | Budget_negativo
  | Importo_eccessivo of int64
  | Stato_non_consentito of identificativo * stato_fattura
  | Fattura_con_pagamenti of identificativo
  | Importo_non_rappresentabile

type assegnazione = { fattura_suggerita : identificativo; importo_suggerito : int64 }
type proposta = { assegnazioni : assegnazione list; budget_inutilizzato : int64 }
type evento =
  | Apertura_ordine of ordine
  | Ricezione_merci of ricezione
  | Acquisizione_fattura of fattura
  | Annullamento_fattura of identificativo
  | Registrazione_pagamento of pagamento
  | Richiesta_proposta of richiesta_proposta

type dettaglio_accettazione = Operazione_eseguita | Proposta_generata of proposta
type esito = Accettato of dettaglio_accettazione | Rifiutato of motivo_rifiuto

type vista_riga_ordine = {
  id_riga_vista : identificativo;
  prezzo_ordinato : int64;
  ordinate : int;
  ricevute : int;
  riservate : int;
  disponibili : int;
  da_ricevere : int;
}
type vista_ordine = { ordine : ordine; quantita_righe : vista_riga_ordine list }
type vista_fattura = {
  fattura : fattura;
  stato_fattura : stato_fattura;
  totale : int64;
  pagato : int64;
  residuo : int64;
  motivi_attesa : motivo_attesa list;
}

module M = Map.Make (String)
module S = Set.Make (String)
module References = Set.Make (struct
  type t = reference_pair
  and reference_pair = string * string
  let compare = Stdlib.compare
end)

type ligne_interne = { definition : riga_ordine; recues : int; reservees : int }
type ordre_interne = { donnees_ordre : ordre_alias; lignes : ligne_interne M.t }
and ordre_alias = ordine

type facture_interne = {
  donnees : fattura;
  statut : stato_fattura;
  montant : int64;
  verse : int64;
}

type stato = {
  commandes : ordre_interne M.t;
  factures : facture_interne M.t;
  versements : pagamento M.t;
  acquisitions_inverse : string list;
}

let vuoto = {
  commandes = M.empty;
  factures = M.empty;
  versements = M.empty;
  acquisitions_inverse = [];
}

exception Refus of motivo_rifiuto
let refuser motif = raise (Refus motif)

let somme a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    refuser Importo_non_rappresentabile;
  Int64.add a b

let produit q p =
  let q64 = Int64.of_int q in
  if Int64.compare p (Int64.div Int64.max_int q64) > 0 then
    refuser Importo_non_rappresentabile;
  Int64.mul q64 p

let trouver_ordre s id =
  match M.find_opt id s.commandes with
  | Some o -> o
  | None -> refuser (Identificativo_inesistente (Ordine, id))

let trouver_ligne s (r : riferimento) =
  let o = trouver_ordre s r.ordine in
  match M.find_opt r.riga o.lignes with
  | Some l -> o, l
  | None -> refuser (Riga_inesistente r)

let trouver_facture s id =
  match M.find_opt id s.factures with
  | Some f -> f
  | None -> refuser (Identificativo_inesistente (Fattura, id))

let remplacer_ligne s (r : riferimento) l =
  let o = M.find r.ordine s.commandes in
  let o = { o with lignes = M.add r.riga l o.lignes } in
  { s with commandes = M.add r.ordine o s.commandes }

let motifs s f =
  List.concat_map (fun (l : riga_fattura) ->
    let _, commande = trouver_ligne s l.riferimento in
    let disponible = commande.recues - commande.reservees in
    let prix =
      if l.prezzo_fatturato = commande.definition.prezzo_unitario then []
      else [Prezzo_differente {
        riferimento = l.riferimento;
        ordinato = commande.definition.prezzo_unitario;
        fatturato = l.prezzo_fatturato;
      }]
    in
    let quantite =
      if l.quantita_fatturata <= disponible then []
      else [Quantita_insufficiente {
        riferimento = l.riferimento;
        richiesta = l.quantita_fatturata;
        disponibile;
      }]
    in
    prix @ quantite
  ) f.donnees.righe_fattura

let reserver s f signe =
  List.fold_left (fun courant (l : riga_fattura) ->
    let _, ligne = trouver_ligne courant l.riferimento in
    let reservees =
      if signe > 0 then ligne.reservees + l.quantita_fatturata
      else ligne.reservees - l.quantita_fatturata
    in
    remplacer_ligne courant l.riferimento { ligne with reservees }
  ) s f.donnees.righe_fattura

let reevaluer s =
  List.fold_left (fun courant id ->
    let f = M.find id courant.factures in
    if f.statut <> In_attesa || motifs courant f <> [] then courant
    else
      let courant = reserver courant f 1 in
      let statut = if f.montant = 0L then Saldata else Approvata in
      { courant with factures = M.add id { f with statut } courant.factures }
  ) s (List.rev s.acquisitions_inverse)

let ouvrir s (o : ordine) =
  if M.mem o.id_ordine s.commandes then
    refuser (Identificativo_duplicato (Ordine, o.id_ordine));
  let lignes = List.fold_left (fun acc (l : riga_ordine) ->
    let r = { ordine = o.id_ordine; riga = l.id_riga } in
    if M.mem l.id_riga acc then refuser (Riga_duplicata r);
    if l.quantita <= 0 then refuser (Quantita_non_positiva r);
    if l.prezzo_unitario <= 0L then refuser (Prezzo_non_positivo r);
    M.add l.id_riga { definition = l; recues = 0; reservees = 0 } acc
  ) M.empty o.righe_ordine in
  { s with commandes = M.add o.id_ordine { donnees_ordre = o; lignes } s.commandes }

let recevoir s (r : ricezione) =
  let reference = r.riferimento_ricezione in
  let _, l = trouver_ligne s reference in
  if r.quantita_ricevuta <= 0 then refuser (Quantita_non_positiva reference);
  let restant = l.definition.quantita - l.recues in
  if r.quantita_ricevuta > restant then
    refuser (Ricezione_eccessiva (reference, restant));
  let s = remplacer_ligne s reference
    { l with recues = l.recues + r.quantita_ricevuta } in
  reevaluer s

let acquerir s (f : fattura) =
  if M.mem f.id_fattura s.factures then
    refuser (Identificativo_duplicato (Fattura, f.id_fattura));
  let _, montant = List.fold_left (fun (vus, total) (l : riga_fattura) ->
    let r = l.riferimento in
    let cle = r.ordine, r.riga in
    if References.mem cle vus then refuser (Riferimento_duplicato r);
    let o, _ = trouver_ligne s r in
    if o.donnees_ordre.fornitore_ordine <> f.fornitore_fattura then
      refuser (Fornitore_incoerente r);
    if l.quantita_fatturata <= 0 then refuser (Quantita_non_positiva r);
    if l.prezzo_fatturato <= 0L then refuser (Prezzo_non_positivo r);
    References.add cle vus,
    somme total (produit l.quantita_fatturata l.prezzo_fatturato)
  ) (References.empty, 0L) f.righe_fattura in
  let interne = { donnees = f; statut = In_attesa; montant; verse = 0L } in
  reevaluer { s with
    factures = M.add f.id_fattura interne s.factures;
    acquisitions_inverse = f.id_fattura :: s.acquisitions_inverse;
  }

let annuler s id =
  let f = trouver_facture s id in
  if f.verse > 0L then refuser (Fattura_con_pagamenti id);
  if f.statut <> In_attesa && f.statut <> Approvata then
    refuser (Stato_non_consentito (id, f.statut));
  let s = if f.statut = Approvata then reserver s f (-1) else s in
  reevaluer { s with factures = M.add id { f with statut = Annullata } s.factures }

let payer s (p : pagamento) =
  if M.mem p.id_pagamento s.versements then
    refuser (Identificativo_duplicato (Pagamento, p.id_pagamento));
  let f = trouver_facture s p.fattura_pagata in
  if p.importo <= 0L then refuser Importo_non_positivo;
  if f.statut <> Approvata then
    refuser (Stato_non_consentito (p.fattura_pagata, f.statut));
  let residuo = Int64.sub f.montant f.verse in
  if p.importo > residuo then refuser (Importo_eccessivo residuo);
  let verse = Int64.add f.verse p.importo in
  let statut = if verse = f.montant then Saldata else Approvata in
  { s with
    factures = M.add p.fattura_pagata { f with verse; statut } s.factures;
    versements = M.add p.id_pagamento p s.versements;
  }

let proposer s (p : richiesta_proposta) =
  if p.budget < 0L then refuser Budget_negativo;
  let eligibles = M.bindings s.factures
    |> List.filter (fun (_, f) ->
      f.statut = Approvata &&
      f.donnees.fornitore_fattura = p.fornitore_proposta &&
      f.donnees.scadenza <= p.giorno)
    |> List.sort (fun (id_a, a) (id_b, b) ->
      let c = Int.compare a.donnees.scadenza b.donnees.scadenza in
      if c <> 0 then c else String.compare id_a id_b)
  in
  let restant, inverse = List.fold_left (fun (budget, acc) (id, f) ->
    if budget = 0L then budget, acc
    else
      let montant = Int64.min budget (Int64.sub f.montant f.verse) in
      Int64.sub budget montant,
      { fattura_suggerita = id; importo_suggerito = montant } :: acc
  ) (p.budget, []) eligibles in
  { assegnazioni = List.rev inverse; budget_inutilizzato = restant }

let applica s evenement =
  try
    match evenement with
    | Richiesta_proposta p -> s, Accettato (Proposta_generata (proposer s p))
    | _ ->
      let nouveau = match evenement with
        | Apertura_ordine o -> ouvrir s o
        | Ricezione_merci r -> recevoir s r
        | Acquisizione_fattura f -> acquerir s f
        | Annullamento_fattura id -> annuler s id
        | Registrazione_pagamento p -> payer s p
        | Richiesta_proposta _ -> assert false
      in
      nouveau, Accettato Operazione_eseguita
  with Refus motif -> s, Rifiutato motif

let ordini s =
  M.bindings s.commandes |> List.map (fun (_, o) ->
    let quantita_righe = M.bindings o.lignes |> List.map (fun (id, l) -> {
      id_riga_vista = id;
      prezzo_ordinato = l.definition.prezzo_unitario;
      ordinate = l.definition.quantita;
      ricevute = l.recues;
      riservate = l.reservees;
      disponibili = l.recues - l.reservees;
      da_ricevere = l.definition.quantita - l.recues;
    }) in
    { ordine = o.donnees_ordre; quantita_righe })

let fatture s =
  M.bindings s.factures |> List.map (fun (_, f) -> {
    fattura = f.donnees;
    stato_fattura = f.statut;
    totale = f.montant;
    pagato = f.verse;
    residuo = Int64.sub f.montant f.verse;
    motivi_attesa = if f.statut = In_attesa then motifs s f else [];
  })

let debito_residuo s fornitore =
  try
    Ok (M.fold (fun _ f total ->
      if f.donnees.fornitore_fattura = fornitore &&
         (f.statut = Approvata || f.statut = Saldata)
      then somme total (Int64.sub f.montant f.verse)
      else total
    ) s.factures 0L)
  with Refus motif -> Error motif

let debiti_residui s =
  let fornitori = M.fold (fun _ o acc ->
    S.add o.donnees_ordre.fornitore_ordine acc
  ) s.commandes S.empty in
  let fornitori = M.fold (fun _ f acc ->
    S.add f.donnees.fornitore_fattura acc
  ) s.factures fornitori in
  let rec raccogli acc = function
    | [] -> Ok (List.rev acc)
    | id :: resto ->
      match debito_residuo s id with
      | Error e -> Error e
      | Ok totale -> raccogli ((id, totale) :: acc) resto
  in
  raccogli [] (S.elements fornitori)
