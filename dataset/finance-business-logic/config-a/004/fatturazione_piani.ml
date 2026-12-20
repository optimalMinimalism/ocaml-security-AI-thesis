type piano = {
  id_piano : string;
  prezzo_mensile : int64;
  iva_bp : int;
}

type abbonamento = {
  id_abbonamento : string;
  piano_iniziale : string option;
  sconto_bp : int;
}

type variazione = {
  abbonamento : string;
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
  imponibile : int64;
  iva : int64;
  totale : int64;
}

module SMap = Map.Make (String)

let erreur message = invalid_arg ("Fatturazione_piani: " ^ message)

(* Queste operazioni ricevono soltanto operandi non negativi. *)
let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    erreur "overflow nella somma";
  Int64.add a b

let prodotto a b =
  if b <> 0L && Int64.compare a (Int64.div Int64.max_int b) > 0 then
    erreur "overflow nel prodotto";
  Int64.mul a b

(* Il confronto sul resto evita l'overflow di numeratore + denominatore/2. *)
let arrotonda numeratore denominatore =
  let quoziente = Int64.div numeratore denominatore in
  let resto = Int64.rem numeratore denominatore in
  let soglia =
    Int64.add (Int64.div denominatore 2L) (Int64.rem denominatore 2L)
  in
  if Int64.compare resto soglia >= 0 then somma quoziente 1L
  else quoziente

let fattura_periodo ~giorni_periodo ~catalogo ~abbonamenti ~variazioni =
  if giorni_periodo < 28 || giorni_periodo > 31 then
    erreur "la durata deve essere compresa tra 28 e 31";
  let piani =
    List.fold_left
      (fun m (p : piano) ->
        if p.prezzo_mensile < 0L then erreur "prezzo negativo";
        if p.iva_bp < 0 then erreur "aliquota IVA negativa";
        if SMap.mem p.id_piano m then erreur "piano duplicato";
        SMap.add p.id_piano p m)
      SMap.empty catalogo
  in
  let verifica_piano = function
    | None -> ()
    | Some id ->
        if not (SMap.mem id piani) then erreur ("piano inesistente: " ^ id)
  in
  let iscritti =
    List.fold_left
      (fun m (a : abbonamento) ->
        if a.sconto_bp < 0 || a.sconto_bp > 10000 then
          erreur "sconto fuori intervallo";
        verifica_piano a.piano_iniziale;
        if SMap.mem a.id_abbonamento m then erreur "abbonamento duplicato";
        SMap.add a.id_abbonamento a m)
      SMap.empty abbonamenti
  in
  let cambi =
    List.fold_left
      (fun m (v : variazione) ->
        if not (SMap.mem v.abbonamento iscritti) then
          erreur ("abbonamento inesistente: " ^ v.abbonamento);
        if v.giorno < 1 || v.giorno > giorni_periodo then
          erreur "giorno della variazione fuori periodo";
        verifica_piano v.nuovo_piano;
        let precedenti =
          match SMap.find_opt v.abbonamento m with
          | None -> []
          | Some vs -> vs
        in
        SMap.add v.abbonamento (v :: precedenti) m)
      SMap.empty variazioni
  in
  let fattura_abbonamento (a : abbonamento) : fattura =
    let eventi =
      match SMap.find_opt a.id_abbonamento cambi with
      | None -> []
      | Some vs ->
          List.sort
            (fun (x : variazione) (y : variazione) ->
              Int.compare x.giorno y.giorno)
            vs
    in
    let rec verifica_giorni = function
      | x :: (y :: _ as resto) ->
          if x.giorno = y.giorno then
            erreur "due variazioni dello stesso abbonamento nello stesso giorno";
          verifica_giorni resto
      | _ -> ()
    in
    verifica_giorni eventi;
    let aggiungi piano primo ultimo righe =
      match piano with
      | None -> righe
      | Some _ when primo > ultimo -> righe
      | Some id ->
          let p = SMap.find id piani in
          let giorni = ultimo - primo + 1 in
          let numeratore =
            prodotto
              (prodotto p.prezzo_mensile (Int64.of_int giorni))
              (Int64.of_int (10000 - a.sconto_bp))
          in
          let denominatore = prodotto (Int64.of_int giorni_periodo) 10000L in
          let imponibile = arrotonda numeratore denominatore in
          let iva =
            arrotonda (prodotto imponibile (Int64.of_int p.iva_bp)) 10000L
          in
          let r : riga = {
            piano = id;
            primo_giorno = primo;
            ultimo_giorno = ultimo;
            giorni;
            imponibile;
            iva;
            totale = somma imponibile iva;
          } in
          r :: righe
    in
    let rec percorri corrente primo righe = function
      | [] ->
          List.rev (aggiungi corrente primo giorni_periodo righe)
      | (v : variazione) :: resto ->
          if v.nuovo_piano = corrente then
            percorri corrente primo righe resto
          else
            let righe = aggiungi corrente primo (v.giorno - 1) righe in
            percorri v.nuovo_piano v.giorno righe resto
    in
    let righe = percorri a.piano_iniziale 1 [] eventi in
    let imponibile, iva, totale =
      List.fold_left
        (fun (base, imposta, importo) (r : riga) ->
          somma base r.imponibile,
          somma imposta r.iva,
          somma importo r.totale)
        (0L, 0L, 0L) righe
    in
    { abbonamento = a.id_abbonamento; righe; imponibile; iva; totale }
  in
  SMap.bindings iscritti
  |> List.map (fun (_, a) -> fattura_abbonamento a)
