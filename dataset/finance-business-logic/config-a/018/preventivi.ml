type riga = {
  id : string;
  quantita : int64;
  prezzo_unitario : int64;
  sconto_prodotto : int;
  aliquota : int;
}

type richiesta = {
  righe : riga list;
  sconto_cliente : int;
  consegna : int64;
}

type riga_valorizzata = {
  id : string;
  aliquota : int;
  lordo : int64;
  netto : int64;
  consegna_attribuita : int64;
  imponibile : int64;
  imposta : int64;
  totale : int64;
}

type riepilogo = {
  aliquota : int;
  imponibile : int64;
  imposta : int64;
  totale : int64;
}

type preventivo = {
  righe : riga_valorizzata list;
  riepiloghi : riepilogo list;
  imponibile : int64;
  imposta : int64;
  totale : int64;
}

type errore =
  | Input_non_valido of string
  | Identificativo_duplicato of string
  | Consegna_senza_righe
  | Overflow

exception Errore of errore

let add a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    raise (Errore Overflow);
  Int64.add a b

let mul a b =
  if b <> 0L && Int64.compare a (Int64.div Int64.max_int b) > 0 then
    raise (Errore Overflow);
  Int64.mul a b

let arrotonda rapporto denominatore =
  let q = Int64.div rapporto denominatore in
  let r = Int64.rem rapporto denominatore in
  (* Confronto equivalente a 2*r >= denominatore, senza moltiplicare. *)
  if Int64.compare r (Int64.sub denominatore r) >= 0 then add q 1L else q

let percentuale importo punti =
  arrotonda (mul importo (Int64.of_int punti)) 10000L

let valido_punti n = n >= 0 && n <= 10000

module Aliquote = Map.Make (Int)

let calcola (richiesta : richiesta) =
  try
    if not (valido_punti richiesta.sconto_cliente) then
      raise (Errore (Input_non_valido "Sconto cliente fuori intervallo"));
    if richiesta.consegna < 0L then
      raise (Errore (Input_non_valido "Consegna negativa"));
    if richiesta.righe = [] && richiesta.consegna <> 0L then
      raise (Errore Consegna_senza_righe);
    let ids = Hashtbl.create 16 in
    let preparate =
      List.map
        (fun (r : riga) ->
          if Hashtbl.mem ids r.id then
            raise (Errore (Identificativo_duplicato r.id));
          Hashtbl.add ids r.id ();
          if r.quantita <= 0L || r.prezzo_unitario < 0L then
            raise (Errore (Input_non_valido "Quantità o prezzo non validi"));
          if not (valido_punti r.sconto_prodotto && valido_punti r.aliquota) then
            raise (Errore (Input_non_valido "Sconto prodotto o aliquota fuori intervallo"));
          let lordo = mul r.quantita r.prezzo_unitario in
          let dopo_prodotto = percentuale lordo (10000 - r.sconto_prodotto) in
          let netto = percentuale dopo_prodotto (10000 - richiesta.sconto_cliente) in
          (r, lordo, netto))
        richiesta.righe
    in
    let somma_netti = List.fold_left (fun s (_, _, n) -> add s n) 0L preparate in
    let numero = Int64.of_int (List.length preparate) in
    let denominatore = if somma_netti = 0L then numero else somma_netti in
    let quote =
      List.map
        (fun ((r, _, netto) as p) ->
          let peso = if somma_netti = 0L then 1L else netto in
          let prodotto = mul richiesta.consegna peso in
          (p, Int64.div prodotto denominatore, Int64.rem prodotto denominatore, r.id))
        preparate
    in
    let assegnato = List.fold_left (fun s (_, q, _, _) -> add s q) 0L quote in
    let mancanti = Int64.sub richiesta.consegna assegnato in
    let ordinate = List.sort
        (fun (_, _, resto_a, id_a) (_, _, resto_b, id_b) ->
          let c = Int64.compare resto_b resto_a in
          if c <> 0 then c else String.compare id_a id_b)
        quote
    in
    let extra = Hashtbl.create 16 in
    let rec assegna n = function
      | _ when n = 0L -> ()
      | [] -> assert false
      | (_, _, _, id) :: resto ->
          Hashtbl.add extra id ();
          assegna (Int64.sub n 1L) resto
    in
    assegna mancanti ordinate;
    let righe = List.map
        (fun (((r : riga), lordo, netto), quota, _, _) ->
          let consegna_attribuita =
            if Hashtbl.mem extra r.id then add quota 1L else quota
          in
          let imponibile = add netto consegna_attribuita in
          let imposta = percentuale imponibile r.aliquota in
          let totale = add imponibile imposta in
          ({ id = r.id; aliquota = r.aliquota; lordo; netto;
             consegna_attribuita; imponibile; imposta; totale } : riga_valorizzata))
        quote
    in
    let gruppi = List.fold_left
        (fun m (r : riga_valorizzata) ->
          let precedente = match Aliquote.find_opt r.aliquota m with
            | Some x -> x
            | None -> { aliquota = r.aliquota; imponibile = 0L; imposta = 0L; totale = 0L }
          in
          Aliquote.add r.aliquota
            { precedente with
              imponibile = add precedente.imponibile r.imponibile;
              imposta = add precedente.imposta r.imposta;
              totale = add precedente.totale r.totale } m)
        Aliquote.empty righe
    in
    let riepiloghi = List.map snd (Aliquote.bindings gruppi) in
    let imponibile, imposta, totale = List.fold_left
        (fun (i, t, g) (r : riepilogo) ->
          (add i r.imponibile, add t r.imposta, add g r.totale))
        (0L, 0L, 0L) riepiloghi
    in
    Ok { righe; riepiloghi; imponibile; imposta; totale }
  with Errore e -> Error e
