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

type importi = {
  imponibile : int64;
  imposta : int64;
  totale : int64;
}

type riga_valorizzata = {
  prodotto : riga;
  lordo : int64;
  netto : int64;
  consegna_attribuita : int64;
  importi : importi;
}

type riepilogo = {
  aliquota : int;
  importi : importi;
}

type preventivo = {
  righe : riga_valorizzata list;
  riepiloghi : riepilogo list;
  totale_generale : importi;
}

type errore =
  | Dato_non_valido of string
  | Identificativo_duplicato of string
  | Consegna_senza_righe
  | Overflow of string

exception Errore of errore

let fallisci e = raise (Errore e)

(* Tutti gli operandi di queste funzioni sono non negativi. *)
let somma contesto a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    fallisci (Overflow contesto);
  Int64.add a b

let prodotto contesto a b =
  if b <> 0L && Int64.compare a (Int64.div Int64.max_int b) > 0 then
    fallisci (Overflow contesto);
  Int64.mul a b

let punti_base campo n =
  if n < 0 || n > 10000 then
    fallisci (Dato_non_valido (campo ^ ": valore fuori da 0..10000"))

let arrotonda_punti_base contesto importo fattore =
  let p = prodotto contesto importo (Int64.of_int fattore) in
  let q = Int64.div p 10000L in
  let r = Int64.rem p 10000L in
  if Int64.compare r 5000L >= 0 then somma contesto q 1L else q

let zero : importi = { imponibile = 0L; imposta = 0L; totale = 0L }

let somma_importi (a : importi) (b : importi) : importi =
  {
    imponibile = somma "somma imponibili" a.imponibile b.imponibile;
    imposta = somma "somma imposte" a.imposta b.imposta;
    totale = somma "somma totali" a.totale b.totale;
  }

module IdSet = Set.Make (String)
module Aliquote = Map.Make (Int)

let calcola (richiesta : richiesta) : (preventivo, errore) result =
  try
    punti_base "sconto cliente" richiesta.sconto_cliente;
    if Int64.compare richiesta.consegna 0L < 0 then
      fallisci (Dato_non_valido "consegna negativa");
    let _ = List.fold_left
      (fun ids (r : riga) ->
        if IdSet.mem r.id ids then
          fallisci (Identificativo_duplicato r.id);
        if Int64.compare r.quantita 0L <= 0 then
          fallisci (Dato_non_valido (r.id ^ ": quantita non positiva"));
        if Int64.compare r.prezzo_unitario 0L < 0 then
          fallisci (Dato_non_valido (r.id ^ ": prezzo negativo"));
        punti_base (r.id ^ ": sconto prodotto") r.sconto_prodotto;
        punti_base (r.id ^ ": aliquota") r.aliquota;
        IdSet.add r.id ids)
      IdSet.empty richiesta.righe
    in
    if richiesta.righe = [] && richiesta.consegna <> 0L then
      fallisci Consegna_senza_righe;
    let preparate = Array.of_list richiesta.righe |> Array.map
      (fun (r : riga) ->
        let lordo = prodotto (r.id ^ ": lordo") r.quantita r.prezzo_unitario in
        let dopo_prodotto = arrotonda_punti_base
          (r.id ^ ": sconto prodotto") lordo (10000 - r.sconto_prodotto) in
        let netto = arrotonda_punti_base
          (r.id ^ ": sconto cliente") dopo_prodotto
          (10000 - richiesta.sconto_cliente) in
        (r, lordo, netto))
    in
    let n = Array.length preparate in
    let somma_netti = Array.fold_left
      (fun acc (_, _, netto) -> somma "somma netti" acc netto)
      0L preparate in
    let quote = Array.make n 0L in
    if n > 0 then begin
      let tutti_zero = somma_netti = 0L in
      let denominatore =
        if tutti_zero then Int64.of_int n else somma_netti in
      let resti = Array.init n (fun i ->
        let (_, _, netto) = preparate.(i) in
        let peso = if tutti_zero then 1L else netto in
        let numeratore = prodotto "ripartizione consegna"
          richiesta.consegna peso in
        quote.(i) <- Int64.div numeratore denominatore;
        (i, Int64.rem numeratore denominatore)) in
      let assegnato = Array.fold_left (somma "somma quote") 0L quote in
      let mancanti = Int64.sub richiesta.consegna assegnato in
      Array.sort
        (fun (i, resto_i) (j, resto_j) ->
          let c = Int64.compare resto_j resto_i in
          if c <> 0 then c
          else
            let (ri, _, _) = preparate.(i) in
            let (rj, _, _) = preparate.(j) in
            String.compare ri.id rj.id)
        resti;
      (* Per il metodo dei maggiori resti: 0 <= mancanti < n. *)
      for k = 0 to Int64.to_int mancanti - 1 do
        let (i, _) = resti.(k) in
        quote.(i) <- somma "centesimo residuo" quote.(i) 1L
      done
    end;
    let valorizzate = Array.mapi
      (fun i (r, lordo, netto) ->
        let consegna_attribuita = quote.(i) in
        let imponibile = somma (r.id ^ ": imponibile")
          netto consegna_attribuita in
        let imposta = arrotonda_punti_base
          (r.id ^ ": imposta") imponibile r.aliquota in
        let totale = somma (r.id ^ ": totale") imponibile imposta in
        { prodotto = r; lordo; netto; consegna_attribuita;
          importi = { imponibile; imposta; totale } })
      preparate in
    let per_aliquota, totale_generale = Array.fold_left
      (fun (mappa, totale) (r : riga_valorizzata) ->
        let aliquota = r.prodotto.aliquota in
        let precedente = match Aliquote.find_opt aliquota mappa with
          | None -> zero
          | Some importi -> importi
        in
        (Aliquote.add aliquota (somma_importi precedente r.importi) mappa,
         somma_importi totale r.importi))
      (Aliquote.empty, zero) valorizzate in
    let riepiloghi = Aliquote.bindings per_aliquota
      |> List.map (fun (aliquota, importi) -> ({ aliquota; importi } : riepilogo)) in
    Ok { righe = Array.to_list valorizzate; riepiloghi; totale_generale }
  with Errore e -> Error e
