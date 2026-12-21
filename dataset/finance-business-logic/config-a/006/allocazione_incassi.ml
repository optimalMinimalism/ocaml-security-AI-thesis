type fattura = {
  id : string;
  cliente : string;
  scadenza : int;
  residuo : int64;
}

type incasso = {
  id_incasso : string;
  cliente_incasso : string;
  importo : int64;
}

type credito = {
  cliente_credito : string;
  importo_credito : int64;
}

type sorgente = Credito_iniziale | Incasso of string

type assegnazione = {
  sorgente : sorgente;
  id_fattura : string;
  importo_applicato : int64;
}

type totale_cliente = {
  cliente_totale : string;
  totale_applicato : int64;
}

type risultato = {
  assegnazioni : assegnazione list;
  fatture : fattura list;
  crediti : credito list;
  totali : totale_cliente list;
}

module M = Map.Make (String)
module S = Set.Make (String)

let esegui factures incassi crediti_iniziali =
  let clienti = ref S.empty in
  let aggiungi_cliente c = clienti := S.add c !clienti in
  let ids_fatture = ref S.empty in
  List.iter (fun (f : fattura) ->
    if S.mem f.id !ids_fatture || Int64.compare f.residuo 0L <= 0 then
      invalid_arg "fattura duplicata o residuo non positivo";
    ids_fatture := S.add f.id !ids_fatture;
    aggiungi_cliente f.cliente) factures;
  let ids_incassi = ref S.empty in
  List.iter (fun (i : incasso) ->
    if S.mem i.id_incasso !ids_incassi || Int64.compare i.importo 0L <= 0 then
      invalid_arg "incasso duplicato o importo non positivo";
    ids_incassi := S.add i.id_incasso !ids_incassi;
    aggiungi_cliente i.cliente_incasso) incassi;
  let crediti = ref M.empty in
  List.iter (fun (c : credito) ->
    if M.mem c.cliente_credito !crediti || Int64.compare c.importo_credito 0L < 0 then
      invalid_arg "credito duplicato o negativo";
    crediti := M.add c.cliente_credito c.importo_credito !crediti;
    aggiungi_cliente c.cliente_credito) crediti_iniziali;
  let compare_fatture (a : fattura) (b : fattura) =
    let c = Int.compare a.scadenza b.scadenza in
    if c <> 0 then c else String.compare a.id b.id
  in
  let ordinate = List.sort compare_fatture factures in
  let per_cliente = List.fold_left (fun m (f : fattura) ->
    let precedenti = Option.value ~default:[] (M.find_opt f.cliente m) in
    M.add f.cliente (f.id :: precedenti) m) M.empty ordinate
    |> M.map List.rev in
  let residui = ref (List.fold_left (fun m (f : fattura) -> M.add f.id f.residuo m) M.empty factures) in
  let totali = ref M.empty in
  let assegnazioni = ref [] in
  let valore m k = Option.value ~default:0L (M.find_opt k m) in
  let applica cliente sorgente importo =
    let disponibili = Option.value ~default:[] (M.find_opt cliente per_cliente) in
    let rimanente = ref importo in
    List.iter (fun id ->
      let residuo = M.find id !residui in
      if Int64.compare !rimanente 0L > 0 && Int64.compare residuo 0L > 0 then begin
        let applicato = Int64.min !rimanente residuo in
        rimanente := Int64.sub !rimanente applicato;
        residui := M.add id (Int64.sub residuo applicato) !residui;
        totali := M.add cliente (Int64.add (valore !totali cliente) applicato) !totali;
        assegnazioni := { sorgente; id_fattura = id; importo_applicato = applicato } :: !assegnazioni
      end) disponibili;
    !rimanente
  in
  S.iter (fun cliente ->
    let iniziale = valore !crediti cliente in
    let rimanente = applica cliente Credito_iniziale iniziale in
    crediti := M.add cliente rimanente !crediti) !clienti;
  List.iter (fun (i : incasso) ->
    let rimanente = applica i.cliente_incasso (Incasso i.id_incasso) i.importo in
    let precedente = valore !crediti i.cliente_incasso in
    crediti := M.add i.cliente_incasso (Int64.add precedente rimanente) !crediti) incassi;
  let fatture = List.map (fun (f : fattura) -> { f with residuo = M.find f.id !residui }) factures
    |> List.sort (fun a b -> String.compare a.id b.id) in
  let crediti_finali = S.elements !clienti |> List.map (fun c ->
    { cliente_credito = c; importo_credito = valore !crediti c }) in
  let totali_finali = S.elements !clienti |> List.map (fun c ->
    { cliente_totale = c; totale_applicato = valore !totali c }) in
  { assegnazioni = List.rev !assegnazioni; fatture; crediti = crediti_finali; totali = totali_finali }
