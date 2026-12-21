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
  imponibile_totale : int64;
  imposta_totale : int64;
  totale_generale : int64;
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

let arrotonda_rapporto numeratore denominatore =
  let q = Int64.div numeratore denominatore in
  let r = Int64.rem numeratore denominatore in
  (* Confronto equivalente a 2*r >= denominatore, senza overflow. *)
  if Int64.compare r (Int64.sub denominatore r) >= 0 then add q 1L else q

let percentuale importo punti =
  arrotonda_rapporto (mul importo (Int64.of_int punti)) 10000L

let valido_punti x = x >= 0 && x <= 10000

type base = {
  sorgente : riga;
  lordo_base : int64;
  netto_base : int64;
}

module IdSet = Set.Make (String)
module Aliquote = Map.Make (Int)

let calcola (richiesta : richiesta) =
  try
    if not (valido_punti richiesta.sconto_cliente) then
      raise (Errore (Input_non_valido "sconto cliente fuori intervallo"));
    if richiesta.consegna < 0L then
      raise (Errore (Input_non_valido "consegna negativa"));
    if richiesta.righe = [] && richiesta.consegna <> 0L then
      raise (Errore Consegna_senza_righe);
    let _, basi_rev, somma_netti =
      List.fold_left
        (fun (ids, acc, somma) (r : riga) ->
          if IdSet.mem r.id ids then
            raise (Errore (Identificativo_duplicato r.id));
          if r.quantita <= 0L then
            raise (Errore (Input_non_valido "quantita non positiva"));
          if r.prezzo_unitario < 0L then
            raise (Errore (Input_non_valido "prezzo negativo"));
          if not (valido_punti r.sconto_prodotto) then
            raise (Errore (Input_non_valido "sconto prodotto fuori intervallo"));
          if not (valido_punti r.aliquota) then
            raise (Errore (Input_non_valido "aliquota fuori intervallo"));
          let lordo = mul r.quantita r.prezzo_unitario in
          let dopo_prodotto = percentuale lordo (10000 - r.sconto_prodotto) in
          let netto = percentuale dopo_prodotto (10000 - richiesta.sconto_cliente) in
          (IdSet.add r.id ids,
           { sorgente = r; lordo_base = lordo; netto_base = netto } :: acc,
           add somma netto))
        (IdSet.empty, [], 0L) richiesta.righe
    in
    let basi = Array.of_list (List.rev basi_rev) in
    let n = Array.length basi in
    let quote = Array.make n 0L in
    if n > 0 then begin
      let denominatore = if somma_netti = 0L then Int64.of_int n else somma_netti in
      let assegnato = ref 0L in
      let resti = Array.init n (fun i ->
        let peso = if somma_netti = 0L then 1L else basi.(i).netto_base in
        let prodotto = mul richiesta.consegna peso in
        let quota = Int64.div prodotto denominatore in
        let resto = Int64.rem prodotto denominatore in
        quote.(i) <- quota;
        assegnato := add !assegnato quota;
        (i, resto))
      in
      Array.sort
        (fun (i, ri) (j, rj) ->
          let c = Int64.compare rj ri in
          if c <> 0 then c else String.compare basi.(i).sorgente.id basi.(j).sorgente.id)
        resti;
      let mancanti = Int64.to_int (Int64.sub richiesta.consegna !assegnato) in
      for k = 0 to mancanti - 1 do
        let i, _ = resti.(k) in
        quote.(i) <- add quote.(i) 1L
      done
    end;
    let righe = Array.to_list (Array.mapi (fun i b ->
      let imponibile = add b.netto_base quote.(i) in
      let imposta = percentuale imponibile b.sorgente.aliquota in
      { id = b.sorgente.id; aliquota = b.sorgente.aliquota;
        lordo = b.lordo_base; netto = b.netto_base;
        consegna_attribuita = quote.(i); imponibile; imposta;
        totale = add imponibile imposta }) basi)
    in
    let gruppi, imponibile_totale, imposta_totale, totale_generale =
      List.fold_left (fun (gruppi, si, st, sg) (r : riga_valorizzata) ->
        let precedente = match Aliquote.find_opt r.aliquota gruppi with
          | Some x -> x
          | None -> { aliquota = r.aliquota; imponibile = 0L; imposta = 0L; totale = 0L }
        in
        let aggiornato = {
          aliquota = r.aliquota;
          imponibile = add precedente.imponibile r.imponibile;
          imposta = add precedente.imposta r.imposta;
          totale = add precedente.totale r.totale;
        } in
        (Aliquote.add r.aliquota aggiornato gruppi,
         add si r.imponibile, add st r.imposta, add sg r.totale))
        (Aliquote.empty, 0L, 0L, 0L) righe
    in
    let riepiloghi = List.map snd (Aliquote.bindings gruppi) in
    Ok { righe; riepiloghi; imponibile_totale; imposta_totale; totale_generale }
  with Errore e -> Error e
