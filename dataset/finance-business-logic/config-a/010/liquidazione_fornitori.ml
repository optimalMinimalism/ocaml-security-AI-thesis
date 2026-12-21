type id = string

type riga_ordine = { id_riga : id; quantita : int; prezzo : int64 }
type riga_fattura = { ordine : id; riga : id; quantita : int; prezzo : int64 }
type ordine = { id_ordine : id; fornitore : id; righe : riga_ordine list }
type fattura = { id_fattura : id; fornitore : id; scadenza : int; righe : riga_fattura list }

type stato_fattura = In_attesa | Approvata | Saldata | Annullata
type motivo_attesa = Prezzo_differente of int64 * int64 | Quantita_insufficiente of int * int
type attesa_riga = { ordine : id; riga : id; motivi : motivo_attesa list }
type vista_fattura = { fattura : fattura; stato : stato_fattura; totale : int64; residuo : int64; attese : attesa_riga list }
type vista_riga = { id_riga : id; ordinata : int; ricevuta : int; riservata : int; prezzo : int64 }
type vista_ordine = { id_ordine : id; fornitore : id; righe : vista_riga list }
type assegnazione = { fattura : id; importo : int64 }
type proposta = { assegnazioni : assegnazione list; inutilizzato : int64 }

type evento =
  | Apertura_ordine of ordine
  | Ricezione of { ordine : id; riga : id; quantita : int }
  | Acquisizione_fattura of fattura
  | Annullamento_fattura of id
  | Registrazione_pagamento of { id_pagamento : id; fattura : id; importo : int64 }
  | Proposta_pagamento of { fornitore : id; giorno : int; budget : int64 }

type motivo_rifiuto = Identificativo_duplicato | Riferimento_inesistente | Fornitore_incoerente | Dati_non_validi | Quantita_eccessiva | Stato_non_valido | Pagamento_eccessivo | Importo_non_rappresentabile
type esito = Accettato | Proposta of proposta | Rifiutato of motivo_rifiuto

type ligne = { definizione : riga_ordine; ricevuta : int; riservata : int }
type commande = { definition : ordre_dummy; lignes : ligne list }
and ordre_dummy = { identifiant : id; fournisseur : id }
type facture = { definition_f : fattura; statut : stato_fattura; total : int64; restant : int64 }
type stato = { commandes : commande list; factures : facture list; paiements : id list }
let vuoto = { commandes = []; factures = []; paiements = [] }
let positif x = Int64.compare x 0L > 0
let unique xs =
  let rec loop seen = function [] -> true | x :: rest -> if List.mem x seen then false else loop (x :: seen) rest in
  loop [] xs
let trouver_commande s id = List.find_opt (fun c -> c.definition.identifiant = id) s.commandes
let trouver_ligne c id = List.find_opt (fun l -> l.definizione.id_riga = id) c.lignes
let trouver_facture s id = List.find_opt (fun f -> f.definition_f.id_fattura = id) s.factures
let modifier_ligne s oid rid fn =
  { s with commandes = List.map (fun c ->
      if c.definition.identifiant <> oid then c else
      { c with lignes = List.map (fun l -> if l.definizione.id_riga = rid then fn l else l) c.lignes }) s.commandes }
let modifier_facture s id fn =
  { s with factures = List.map (fun f -> if f.definition_f.id_fattura = id then fn f else f) s.factures }
let motifs s (r : riga_fattura) =
  match trouver_commande s r.ordine with
  | None -> assert false
  | Some c -> match trouver_ligne c r.riga with
    | None -> assert false
    | Some l ->
      let p = if r.prezzo <> l.definizione.prezzo then [Prezzo_differente (l.definizione.prezzo, r.prezzo)] else [] in
      let disponible = l.ricevuta - l.riservata in
      let q = if disponible < r.quantita then [Quantita_insufficiente (r.quantita, disponible)] else [] in
      p @ q
let attese s f =
  if f.statut <> In_attesa then [] else
  List.filter_map (fun (r : riga_fattura) ->
    let motivi = motifs s r in if motivi = [] then None else Some { ordine = r.ordine; riga = r.riga; motivi }) f.definition_f.righe
let reserver s f signe =
  List.fold_left (fun s (r : riga_fattura) ->
    modifier_ligne s r.ordine r.riga (fun l -> { l with riservata = l.riservata + signe * r.quantita })) s f.definition_f.righe
let rivaluta s =
  List.fold_left (fun s f ->
    if f.statut = In_attesa && attese s f = [] then
      let s = reserver s f 1 in
      modifier_facture s f.definition_f.id_fattura (fun x -> { x with statut = Approvata })
    else s) s s.factures
let totale (f : fattura) =
  List.fold_left (fun acc (r : riga_fattura) ->
    match acc with None -> None | Some sum ->
      let q = Int64.of_int r.quantita in
      if Int64.compare r.prezzo (Int64.div Int64.max_int q) > 0 then None
      else let v = Int64.mul q r.prezzo in
        if Int64.compare sum (Int64.sub Int64.max_int v) > 0 then None else Some (Int64.add sum v)) (Some 0L) f.righe
let fatture s =
  List.map (fun f -> { fattura = f.definition_f; stato = f.statut; totale = f.total; residuo = f.restant; attese = attese s f }) s.factures
  |> List.sort (fun a b -> String.compare a.fattura.id_fattura b.fattura.id_fattura)
let ordini s =
  List.map (fun c ->
    let righe = List.map (fun l -> { id_riga = l.definizione.id_riga; ordinata = l.definizione.quantita; ricevuta = l.ricevuta; riservata = l.riservata; prezzo = l.definizione.prezzo }) c.lignes
      |> List.sort (fun a b -> String.compare a.id_riga b.id_riga) in
    { id_ordine = c.definition.identifiant; fornitore = c.definition.fournisseur; righe }) s.commandes
  |> List.sort (fun a b -> String.compare a.id_ordine b.id_ordine)
let debito_fornitore s fournisseur =
  List.fold_left (fun sum f ->
    if f.definition_f.fornitore = fournisseur && (f.statut = Approvata || f.statut = Saldata)
    then Int64.add sum f.restant else sum) 0L s.factures
let applica s event =
  let reject r = s, Rifiutato r in
  match event with
  | Apertura_ordine o ->
    if trouver_commande s o.id_ordine <> None then reject Identificativo_duplicato
    else if o.righe = [] || not (unique (List.map (fun (r : riga_ordine) -> r.id_riga) o.righe)) ||
      List.exists (fun (r : riga_ordine) -> r.quantita <= 0 || not (positif r.prezzo)) o.righe then reject Dati_non_validi
    else
      let c = { definition = { identifiant = o.id_ordine; fournisseur = o.fornitore };
                lignes = List.map (fun definizione -> { definizione; ricevuta = 0; riservata = 0 }) o.righe } in
      { s with commandes = c :: s.commandes }, Accettato
  | Ricezione { ordine; riga; quantita } ->
    if quantita <= 0 then reject Dati_non_validi else
    (match trouver_commande s ordine with None -> reject Riferimento_inesistente | Some c ->
      match trouver_ligne c riga with None -> reject Riferimento_inesistente | Some l ->
        if quantita > l.definizione.quantita - l.ricevuta then reject Quantita_eccessiva
        else rivaluta (modifier_ligne s ordine riga (fun l -> { l with ricevuta = l.ricevuta + quantita })), Accettato)
  | Acquisizione_fattura f ->
    if trouver_facture s f.id_fattura <> None then reject Identificativo_duplicato
    else if f.righe = [] || not (unique (List.map (fun (r : riga_fattura) -> r.ordine, r.riga) f.righe)) ||
      List.exists (fun (r : riga_fattura) -> r.quantita <= 0 || not (positif r.prezzo)) f.righe then reject Dati_non_validi
    else if List.exists (fun (r : riga_fattura) -> match trouver_commande s r.ordine with None -> true | Some c -> trouver_ligne c r.riga = None) f.righe then reject Riferimento_inesistente
    else if List.exists (fun (r : riga_fattura) -> match trouver_commande s r.ordine with Some c -> c.definition.fournisseur <> f.fornitore | None -> false) f.righe then reject Fornitore_incoerente
    else (match totale f with None -> reject Importo_non_rappresentabile | Some total ->
      (* Il debito aggregato deve restare rappresentabile anche se tutte le fatture attive vengono approvate. *)
      let somma = List.fold_left (fun acc x -> if x.definition_f.fornitore <> f.fornitore || x.statut = Annullata then acc else match acc with None -> None | Some v -> if Int64.compare v (Int64.sub Int64.max_int x.restant) > 0 then None else Some (Int64.add v x.restant)) (Some 0L) s.factures in
      match somma with None -> reject Importo_non_rappresentabile | Some v ->
      if Int64.compare v (Int64.sub Int64.max_int total) > 0 then reject Importo_non_rappresentabile else
      let x = { definition_f = f; statut = In_attesa; total; restant = total } in
      rivaluta { s with factures = s.factures @ [x] }, Accettato)
  | Annullamento_fattura id ->
    (match trouver_facture s id with None -> reject Riferimento_inesistente | Some f ->
      if (f.statut <> In_attesa && f.statut <> Approvata) || f.restant <> f.total then reject Stato_non_valido
      else let s = if f.statut = Approvata then reserver s f (-1) else s in
        rivaluta (modifier_facture s id (fun x -> { x with statut = Annullata })), Accettato)
  | Registrazione_pagamento { id_pagamento; fattura; importo } ->
    if List.mem id_pagamento s.paiements then reject Identificativo_duplicato
    else if not (positif importo) then reject Dati_non_validi
    else (match trouver_facture s fattura with None -> reject Riferimento_inesistente | Some f ->
      if f.statut <> Approvata then reject Stato_non_valido
      else if Int64.compare importo f.restant > 0 then reject Pagamento_eccessivo
      else let restant = Int64.sub f.restant importo in
        let s = modifier_facture s fattura (fun x -> { x with restant; statut = if restant = 0L then Saldata else Approvata }) in
        { s with paiements = id_pagamento :: s.paiements }, Accettato)
  | Proposta_pagamento { fornitore; giorno; budget } ->
    if Int64.compare budget 0L < 0 then reject Dati_non_validi else
    let eligible = List.filter (fun f -> f.definition_f.fornitore = fornitore && f.statut = Approvata && f.definition_f.scadenza <= giorno) s.factures
      |> List.sort (fun a b -> let c = Int.compare a.definition_f.scadenza b.definition_f.scadenza in if c <> 0 then c else String.compare a.definition_f.id_fattura b.definition_f.id_fattura) in
    let inutilizzato, rev = List.fold_left (fun (budget, acc) f ->
      let importo = Int64.min budget f.restant in
      if importo = 0L then budget, acc else Int64.sub budget importo, { fattura = f.definition_f.id_fattura; importo } :: acc) (budget, []) eligible in
    s, Proposta { assegnazioni = List.rev rev; inutilizzato }
