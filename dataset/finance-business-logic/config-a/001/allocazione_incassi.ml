type fattura = {
  id_fattura : string;
  cliente : string;
  scadenza : int;
  residuo : int64;
}

type incasso = {
  id_incasso : string;
  cliente : string;
  importo : int64;
}

type credito_cliente = {
  cliente : string;
  credito : int64;
}

type sorgente =
  | Credito_iniziale
  | Incasso of string

type assegnazione = {
  sorgente : sorgente;
  cliente : string;
  id_fattura : string;
  importo_applicato : int64;
}

type totale_cliente = {
  cliente : string;
  totale_applicato : int64;
}

type risultato = {
  assegnazioni : assegnazione list;
  fatture : fattura list;
  crediti_finali : credito_cliente list;
  totali_applicati : totale_cliente list;
}

module Clienti = Map.Make (String)
module Identificativi = Set.Make (String)

type stato_cliente = {
  fatture_ordinate : fattura list;
  credito_disponibile : int64;
  applicato : int64;
}

let stato_vuoto = {
  fatture_ordinate = [];
  credito_disponibile = 0L;
  applicato = 0L;
}

let errore messaggio = invalid_arg ("Allocazione_incassi.esegui: " ^ messaggio)

let verifica_unicita descrizione valori =
  ignore
    (List.fold_left
       (fun visti valore ->
         if Identificativi.mem valore visti then
           errore (descrizione ^ " duplicato: " ^ valore);
         Identificativi.add valore visti)
       Identificativi.empty valori)

let confronta_fatture (a : fattura) (b : fattura) =
  let confronto = Int.compare a.scadenza b.scadenza in
  if confronto = 0 then String.compare a.id_fattura b.id_fattura
  else confronto

let esegui ~fatture ~incassi ~crediti_iniziali =
  verifica_unicita "identificativo fattura"
    (List.map (fun (f : fattura) -> f.id_fattura) fatture);
  verifica_unicita "identificativo incasso"
    (List.map (fun (i : incasso) -> i.id_incasso) incassi);
  verifica_unicita "cliente nei crediti iniziali"
    (List.map (fun (c : credito_cliente) -> c.cliente) crediti_iniziali);
  List.iter
    (fun (f : fattura) ->
      if Int64.compare f.residuo 0L <= 0 then
        errore ("residuo non positivo: " ^ f.id_fattura))
    fatture;
  List.iter
    (fun (i : incasso) ->
      if Int64.compare i.importo 0L <= 0 then
        errore ("incasso non positivo: " ^ i.id_incasso))
    incassi;
  List.iter
    (fun (c : credito_cliente) ->
      if Int64.compare c.credito 0L < 0 then
        errore ("credito negativo: " ^ c.cliente))
    crediti_iniziali;

  let stati = ref Clienti.empty in
  let leggi cliente =
    match Clienti.find_opt cliente !stati with
    | Some stato -> stato
    | None -> stato_vuoto
  in
  let scrivi cliente stato =
    stati := Clienti.add cliente stato !stati
  in
  List.iter
    (fun (f : fattura) ->
      let stato = leggi f.cliente in
      scrivi f.cliente
        { stato with fatture_ordinate = f :: stato.fatture_ordinate })
    fatture;
  List.iter
    (fun (i : incasso) -> scrivi i.cliente (leggi i.cliente))
    incassi;
  List.iter
    (fun (c : credito_cliente) ->
      let stato = leggi c.cliente in
      scrivi c.cliente { stato with credito_disponibile = c.credito })
    crediti_iniziali;
  stati := Clienti.map
    (fun stato ->
      { stato with
        fatture_ordinate = List.sort confronta_fatture stato.fatture_ordinate })
    !stati;

  let assegnazioni_inverse = ref [] in
  let applica cliente sorgente disponibilita =
    let stato = leggi cliente in
    let rec visita rimanente applicato inverse = function
      | [] -> (List.rev inverse, rimanente, applicato)
      | restanti when rimanente = 0L ->
          (List.rev_append inverse restanti, rimanente, applicato)
      | (f : fattura) :: altre ->
          if f.residuo = 0L then
            visita rimanente applicato (f :: inverse) altre
          else
            let quota =
              if Int64.compare rimanente f.residuo < 0 then rimanente
              else f.residuo
            in
            assegnazioni_inverse :=
              { sorgente; cliente; id_fattura = f.id_fattura;
                importo_applicato = quota }
              :: !assegnazioni_inverse;
            let aggiornata =
              { f with residuo = Int64.sub f.residuo quota }
            in
            visita (Int64.sub rimanente quota)
              (Int64.add applicato quota) (aggiornata :: inverse) altre
    in
    let aggiornate, avanzo, applicato =
      visita disponibilita 0L [] stato.fatture_ordinate
    in
    scrivi cliente
      { stato with
        fatture_ordinate = aggiornate;
        applicato = Int64.add stato.applicato applicato };
    avanzo
  in

  (* Ogni credito viene consumato prima di qualsiasi incasso.
     Un eventuale avanzo implica che tutte le fatture del cliente sono
     estinte: non possono aprirsi nuove fatture durante questa esecuzione. *)
  let clienti_ordinati = List.map fst (Clienti.bindings !stati) in
  List.iter
    (fun cliente ->
      let credito = (leggi cliente).credito_disponibile in
      let avanzo = applica cliente Credito_iniziale credito in
      let stato = leggi cliente in
      scrivi cliente { stato with credito_disponibile = avanzo })
    clienti_ordinati;

  List.iter
    (fun (i : incasso) ->
      let avanzo = applica i.cliente (Incasso i.id_incasso) i.importo in
      let stato = leggi i.cliente in
      scrivi i.cliente
        { stato with
          credito_disponibile = Int64.add stato.credito_disponibile avanzo })
    incassi;

  let riepiloghi = Clienti.bindings !stati in
  let fatture_aggiornate =
    List.fold_left
      (fun acc (_, stato) -> List.rev_append stato.fatture_ordinate acc)
      [] riepiloghi
    |> List.sort (fun (a : fattura) (b : fattura) ->
         String.compare a.id_fattura b.id_fattura)
  in
  let crediti_finali =
    List.map
      (fun (cliente, stato) ->
        { cliente; credito = stato.credito_disponibile })
      riepiloghi
  in
  let totali_applicati =
    List.map
      (fun (cliente, stato) ->
        { cliente; totale_applicato = stato.applicato })
      riepiloghi
  in
  { assegnazioni = List.rev !assegnazioni_inverse;
    fatture = fatture_aggiornate;
    crediti_finali;
    totali_applicati }
