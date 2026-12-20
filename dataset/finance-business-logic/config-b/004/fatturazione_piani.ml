type piano = {
  id_piano : string;
  prezzo_mensile : int64;
  aliquota_iva : int;
}

type abbonamento = {
  id_abbonamento : string;
  piano_iniziale : string option;
  sconto : int;
}

type variazione = {
  abbonamento_id : string;
  giorno : int;
  nuovo_piano : string option;
}

type riga = {
  piano : string;
  primo_giorno : int;
  ultimo_giorno : int;
  giorni : int;
  imponibile : int64;
  iva : int64;
  totale : int64;
}

type fattura = {
  abbonamento : string;
  righe : riga list;
  totale_imponibile : int64;
  totale_iva : int64;
  totale_da_pagare : int64;
}

module M = Map.Make (String)

let errore messaggio =
  invalid_arg ("Fatturazione_piani: " ^ messaggio)

(* Queste operazioni sono usate esclusivamente con operandi non negativi. *)
let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    errore "overflow nella somma";
  Int64.add a b

let prodotto a b =
  if b <> 0L && Int64.compare a (Int64.div Int64.max_int b) > 0 then
    errore "overflow nel prodotto";
  Int64.mul a b

let arrotonda numeratore denominatore =
  let q = Int64.div numeratore denominatore in
  let r = Int64.rem numeratore denominatore in
  (* r >= denominatore-r equivale a 2*r >= denominatore,
     senza introdurre un prodotto potenzialmente traboccante. *)
  if Int64.compare r (Int64.sub denominatore r) >= 0 then
    somma q 1L
  else q

let fattura_periodo ~giorni_periodo ~catalogo ~abbonamenti ~variazioni =
  if giorni_periodo < 28 || giorni_periodo > 31 then
    errore "periodo fuori da 28..31";
  let piani =
    List.fold_left
      (fun m (p : piano) ->
        if M.mem p.id_piano m then errore "identificativo piano duplicato";
        if p.prezzo_mensile < 0L then errore "prezzo negativo";
        if p.aliquota_iva < 0 then errore "aliquota IVA negativa";
        M.add p.id_piano p m)
      M.empty catalogo
  in
  let verifica_piano = function
    | None -> ()
    | Some id ->
        if not (M.mem id piani) then errore ("piano inesistente: " ^ id)
  in
  let iscritti =
    List.fold_left
      (fun m (a : abbonamento) ->
        if M.mem a.id_abbonamento m then
          errore "identificativo abbonamento duplicato";
        if a.sconto < 0 || a.sconto > 10000 then
          errore "sconto fuori da 0..10000";
        verifica_piano a.piano_iniziale;
        M.add a.id_abbonamento a m)
      M.empty abbonamenti
  in
  (* L'opzione esterna distingue assenza di variazione da sospensione. *)
  let eventi = M.map (fun _ -> Array.make giorni_periodo None) iscritti in
  List.iter
    (fun (v : variazione) ->
      if v.giorno < 1 || v.giorno > giorni_periodo then
        errore "giorno della variazione fuori periodo";
      verifica_piano v.nuovo_piano;
      let calendario =
        match M.find_opt v.abbonamento_id eventi with
        | Some calendario -> calendario
        | None -> errore ("abbonamento inesistente: " ^ v.abbonamento_id)
      in
      let indice = v.giorno - 1 in
      if calendario.(indice) <> None then
        errore "due variazioni nello stesso giorno";
      calendario.(indice) <- Some v.nuovo_piano)
    variazioni;
  let denominatore = prodotto (Int64.of_int giorni_periodo) 10000L in
  let prepara id (a : abbonamento) =
    let calendario = M.find id eventi in
    let corrente = ref a.piano_iniziale in
    let attivi =
      Array.init giorni_periodo (fun i ->
        (match calendario.(i) with
         | None -> ()
         | Some nuovo -> corrente := nuovo);
        !corrente)
    in
    let crea_riga piano inizio fine =
      let p = M.find piano piani in
      let giorni = fine - inizio + 1 in
      let numeratore =
        prodotto
          (prodotto p.prezzo_mensile (Int64.of_int giorni))
          (Int64.of_int (10000 - a.sconto))
      in
      let imponibile = arrotonda numeratore denominatore in
      let iva =
        arrotonda (prodotto imponibile (Int64.of_int p.aliquota_iva)) 10000L
      in
      { piano; primo_giorno = inizio; ultimo_giorno = fine;
        giorni; imponibile; iva; totale = somma imponibile iva }
    in
    let rec raccogli indice accumulatore =
      if indice = giorni_periodo then List.rev accumulatore
      else
        match attivi.(indice) with
        | None -> raccogli (indice + 1) accumulatore
        | Some piano ->
            let fine = ref (indice + 1) in
            while !fine < giorni_periodo && attivi.(!fine) = Some piano do
              incr fine
            done;
            (* [fine] è esclusivo nell'array, ma è il giorno finale
               incluso nella numerazione che parte da uno. *)
            let r = crea_riga piano (indice + 1) !fine in
            raccogli !fine (r :: accumulatore)
    in
    let righe = raccogli 0 [] in
    let totale_imponibile, totale_iva, totale_da_pagare =
      List.fold_left
        (fun (netto, imposta, totale) (r : riga) ->
          (somma netto r.imponibile, somma imposta r.iva,
           somma totale r.totale))
        (0L, 0L, 0L) righe
    in
    { abbonamento = id; righe; totale_imponibile; totale_iva;
      totale_da_pagare }
  in
  List.map (fun (id, a) -> prepara id a) (M.bindings iscritti)
