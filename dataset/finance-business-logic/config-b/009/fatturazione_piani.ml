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
  id_abbonamento : string;
  giorno : int;
  nuovo_piano : string option;
}

type riga = {
  id_piano : string;
  primo_giorno : int;
  ultimo_giorno : int;
  giorni : int;
  imponibile : int64;
  iva : int64;
  totale : int64;
}

type fattura = {
  id_abbonamento : string;
  righe : riga list;
  totale_imponibile : int64;
  totale_iva : int64;
  importo_da_pagare : int64;
}

let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    invalid_arg "somma int64 non rappresentabile";
  Int64.add a b

let prodotto a b =
  if b <> 0L && Int64.compare a (Int64.div Int64.max_int b) > 0 then
    invalid_arg "prodotto int64 non rappresentabile";
  Int64.mul a b

(* Il confronto sul resto evita di sommare metà del divisore al numeratore,
   operazione che potrebbe eccedere Int64.max_int. *)
let arrotonda numeratore divisore =
  let q = Int64.div numeratore divisore in
  let r = Int64.rem numeratore divisore in
  let soglia = Int64.add (Int64.div divisore 2L) (Int64.rem divisore 2L) in
  if Int64.compare r soglia >= 0 then somma q 1L else q

let fattura_periodo ~giorni_periodo ~catalogo ~abbonamenti ~variazioni =
  if giorni_periodo < 28 || giorni_periodo > 31 then
    invalid_arg "lunghezza del periodo non valida";
  let piani = Hashtbl.create (List.length catalogo) in
  List.iter (fun (p : piano) ->
    if p.prezzo_mensile < 0L || p.iva_bp < 0 then
      invalid_arg "prezzo o aliquota IVA negativi";
    if Hashtbl.mem piani p.id_piano then invalid_arg "piano duplicato";
    Hashtbl.add piani p.id_piano p
  ) catalogo;
  let verifica_piano = function
    | None -> ()
    | Some id ->
        if not (Hashtbl.mem piani id) then invalid_arg "piano inesistente"
  in
  let iscritti = Hashtbl.create (List.length abbonamenti) in
  List.iter (fun (a : abbonamento) ->
    if a.sconto_bp < 0 || a.sconto_bp > 10000 then
      invalid_arg "sconto non valido";
    verifica_piano a.piano_iniziale;
    if Hashtbl.mem iscritti a.id_abbonamento then
      invalid_arg "abbonamento duplicato";
    Hashtbl.add iscritti a.id_abbonamento ()
  ) abbonamenti;
  let eventi = Hashtbl.create (List.length abbonamenti) in
  let giorni_visti = Hashtbl.create (List.length variazioni) in
  List.iter (fun (v : variazione) ->
    if not (Hashtbl.mem iscritti v.id_abbonamento) then
      invalid_arg "abbonamento della variazione inesistente";
    if v.giorno < 1 || v.giorno > giorni_periodo then
      invalid_arg "giorno della variazione non valido";
    verifica_piano v.nuovo_piano;
    let chiave = (v.id_abbonamento, v.giorno) in
    if Hashtbl.mem giorni_visti chiave then
      invalid_arg "variazioni duplicate nello stesso giorno";
    Hashtbl.add giorni_visti chiave ();
    let precedenti = match Hashtbl.find_opt eventi v.id_abbonamento with
      | None -> [] | Some xs -> xs
    in
    Hashtbl.replace eventi v.id_abbonamento (v :: precedenti)
  ) variazioni;
  let crea_fattura (a : abbonamento) =
    let cambi = match Hashtbl.find_opt eventi a.id_abbonamento with
      | None -> []
      | Some xs -> List.sort (fun (x : variazione) (y : variazione) ->
          Int.compare x.giorno y.giorno) xs
    in
    let crea_riga id primo ultimo =
      let p = Hashtbl.find piani id in
      let giorni = ultimo - primo + 1 in
      let numeratore =
        prodotto (prodotto p.prezzo_mensile (Int64.of_int giorni))
          (Int64.of_int (10000 - a.sconto_bp))
      in
      let divisore = Int64.mul (Int64.of_int giorni_periodo) 10000L in
      let imponibile = arrotonda numeratore divisore in
      let iva = arrotonda (prodotto imponibile (Int64.of_int p.iva_bp)) 10000L in
      { id_piano = id; primo_giorno = primo; ultimo_giorno = ultimo;
        giorni; imponibile; iva; totale = somma imponibile iva }
    in
    let aggiungi stato primo ultimo righe =
      match stato with
      | Some id when primo <= ultimo -> crea_riga id primo ultimo :: righe
      | _ -> righe
    in
    let rec percorri stato primo righe = function
      | [] -> List.rev (aggiungi stato primo giorni_periodo righe)
      | (v : variazione) :: resto ->
          if v.nuovo_piano = stato then percorri stato primo righe resto
          else
            let righe = aggiungi stato primo (v.giorno - 1) righe in
            percorri v.nuovo_piano v.giorno righe resto
    in
    let righe = percorri a.piano_iniziale 1 [] cambi in
    let totale_imponibile, totale_iva, importo_da_pagare =
      List.fold_left (fun (imp, iva, totale) (r : riga) ->
        (somma imp r.imponibile, somma iva r.iva, somma totale r.totale)
      ) (0L, 0L, 0L) righe
    in
    { id_abbonamento = a.id_abbonamento; righe; totale_imponibile;
      totale_iva; importo_da_pagare }
  in
  List.map crea_fattura
    (List.sort (fun (a : abbonamento) (b : abbonamento) ->
       String.compare a.id_abbonamento b.id_abbonamento) abbonamenti)
