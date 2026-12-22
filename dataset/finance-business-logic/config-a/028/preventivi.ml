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
  prodotto : riga;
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
  totale_lordo : int64;
  totale_netto : int64;
  totale_consegna : int64;
  totale_imponibile : int64;
  totale_imposta : int64;
  totale_generale : int64;
}

type errore =
  | Quantita_non_positiva of string
  | Prezzo_negativo of string
  | Punti_base_non_validi of string * int
  | Identificativo_duplicato of string
  | Consegna_negativa
  | Consegna_senza_righe
  | Superamento_int64

exception Errore of errore

let fallisci e = raise (Errore e)

(* Queste operazioni ricevono soltanto interi non negativi. *)
let somma a b =
  if a > Int64.sub Int64.max_int b then fallisci Superamento_int64;
  Int64.add a b

let prodotto a b =
  if b <> 0L && a > Int64.div Int64.max_int b then
    fallisci Superamento_int64;
  Int64.mul a b

(* Divisione esatta di a*b per d, con 0 <= b <= d e d > 0.
   Si elaborano i bit di a: il resto viene raddoppiato e incrementato
   usando sottrazioni prima delle somme, evitando qualsiasi overflow.
   Il quoziente di ogni prefisso è al massimo il prefisso stesso. *)
let rapporto a b d =
  let q = ref 0L and r = ref 0L in
  for bit = 62 downto 0 do
    let complemento = Int64.sub d !r in
    let riporto =
      if !r >= complemento then begin
        r := Int64.sub !r complemento;
        1L
      end else begin
        r := Int64.add !r !r;
        0L
      end
    in
    q := somma (prodotto !q 2L) riporto;
    if Int64.logand (Int64.shift_right_logical a bit) 1L <> 0L then begin
      let complemento = Int64.sub d b in
      if !r >= complemento then begin
        r := Int64.sub !r complemento;
        q := somma !q 1L
      end else
        r := Int64.add !r b
    end
  done;
  (!q, !r)

let arrotonda_punti_base importo fattore =
  let q, r = rapporto importo (Int64.of_int fattore) 10000L in
  if r >= 5000L then somma q 1L else q

let valida_punti_base campo valore =
  if valore < 0 || valore > 10000 then
    fallisci (Punti_base_non_validi (campo, valore))

module Identificativi = Set.Make (String)
module Aliquote = Map.Make (Int)

type preparata = {
  origine : riga;
  lordo_preparato : int64;
  netto_preparato : int64;
}

let calcola (richiesta : richiesta) =
  try
    valida_punti_base "sconto_cliente" richiesta.sconto_cliente;
    if richiesta.consegna < 0L then fallisci Consegna_negativa;
    if richiesta.righe = [] && richiesta.consegna <> 0L then
      fallisci Consegna_senza_righe;
    let visti = ref Identificativi.empty in
    let preparate =
      Array.of_list (List.map (fun (r : riga) ->
        if Identificativi.mem r.id !visti then
          fallisci (Identificativo_duplicato r.id);
        visti := Identificativi.add r.id !visti;
        if r.quantita <= 0L then fallisci (Quantita_non_positiva r.id);
        if r.prezzo_unitario < 0L then fallisci (Prezzo_negativo r.id);
        valida_punti_base ("sconto_prodotto:" ^ r.id) r.sconto_prodotto;
        valida_punti_base ("aliquota:" ^ r.id) r.aliquota;
        let lordo = prodotto r.quantita r.prezzo_unitario in
        let dopo_prodotto =
          arrotonda_punti_base lordo (10000 - r.sconto_prodotto)
        in
        let netto =
          arrotonda_punti_base dopo_prodotto (10000 - richiesta.sconto_cliente)
        in
        { origine = r; lordo_preparato = lordo; netto_preparato = netto }
      ) richiesta.righe)
    in
    let totale_lordo = Array.fold_left
      (fun acc p -> somma acc p.lordo_preparato) 0L preparate in
    let totale_netto = Array.fold_left
      (fun acc p -> somma acc p.netto_preparato) 0L preparate in
    let numero = Array.length preparate in
    let quote = Array.make numero 0L in
    if numero > 0 then begin
      let denominatore =
        if totale_netto = 0L then Int64.of_int numero else totale_netto
      in
      let resti = Array.init numero (fun i ->
        let peso =
          if totale_netto = 0L then 1L else preparate.(i).netto_preparato
        in
        let quota, resto = rapporto richiesta.consegna peso denominatore in
        quote.(i) <- quota;
        (i, resto)
      ) in
      let assegnato = Array.fold_left somma 0L quote in
      let residuo = Int64.sub richiesta.consegna assegnato in
      Array.sort (fun (i, ri) (j, rj) ->
        let confronto = Int64.compare rj ri in
        if confronto <> 0 then confronto
        else String.compare preparate.(i).origine.id preparate.(j).origine.id
      ) resti;
      (* Il residuo è strettamente minore del numero delle righe. *)
      for k = 0 to Int64.to_int residuo - 1 do
        let i, _ = resti.(k) in
        quote.(i) <- somma quote.(i) 1L
      done
    end;
    let righe = Array.to_list (Array.mapi (fun i p ->
      let imponibile = somma p.netto_preparato quote.(i) in
      let imposta = arrotonda_punti_base imponibile p.origine.aliquota in
      let totale = somma imponibile imposta in
      { prodotto = p.origine;
        lordo = p.lordo_preparato;
        netto = p.netto_preparato;
        consegna_attribuita = quote.(i);
        imponibile; imposta; totale }
    ) preparate) in
    let gruppi = List.fold_left (fun gruppi (r : riga_valorizzata) ->
      let aliquota = r.prodotto.aliquota in
      let precedente : riepilogo =
        match Aliquote.find_opt aliquota gruppi with
        | Some valore -> valore
        | None -> { aliquota; imponibile = 0L; imposta = 0L; totale = 0L }
      in
      let aggiornato : riepilogo = {
        aliquota;
        imponibile = somma precedente.imponibile r.imponibile;
        imposta = somma precedente.imposta r.imposta;
        totale = somma precedente.totale r.totale;
      } in
      Aliquote.add aliquota aggiornato gruppi
    ) Aliquote.empty righe in
    let riepiloghi = List.map snd (Aliquote.bindings gruppi) in
    let totale_imponibile, totale_imposta, totale_generale =
      List.fold_left (fun (base, tassa, totale) (r : riga_valorizzata) ->
        (somma base r.imponibile, somma tassa r.imposta,
         somma totale r.totale)
      ) (0L, 0L, 0L) righe
    in
    Ok { righe; riepiloghi; totale_lordo; totale_netto;
         totale_consegna = richiesta.consegna;
         totale_imponibile; totale_imposta; totale_generale }
  with Errore e -> Error e

let descrivi_errore = function
  | Quantita_non_positiva id -> "Quantità non positiva: " ^ id
  | Prezzo_negativo id -> "Prezzo negativo: " ^ id
  | Punti_base_non_validi (campo, valore) ->
      Printf.sprintf "Punti base non validi (%s): %d" campo valore
  | Identificativo_duplicato id -> "Identificativo duplicato: " ^ id
  | Consegna_negativa -> "Consegna negativa"
  | Consegna_senza_righe -> "Consegna non nulla senza righe"
  | Superamento_int64 -> "Importo o somma fuori dall'intervallo int64"
