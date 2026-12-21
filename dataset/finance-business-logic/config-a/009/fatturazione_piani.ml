type piano = {
  id_piano : string;
  prezzo_mensile : int64;
  aliquota_iva : int64;
}

type variazione = { giorno : int; nuovo_piano : string option }

type abbonamento = {
  id_abbonamento : string;
  piano_iniziale : string option;
  sconto : int64;
  variazioni : variazione list;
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
  importo_da_pagare : int64;
}

let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    invalid_arg "overflow nella somma";
  Int64.add a b

let prodotto a b =
  if b <> 0L && Int64.compare a (Int64.div Int64.max_int b) > 0 then
    invalid_arg "overflow nel prodotto";
  Int64.mul a b

(* Il confronto del resto evita l'overflow di numeratore + denominatore/2. *)
let arrotonda numeratore denominatore =
  let q = Int64.div numeratore denominatore in
  let r = Int64.rem numeratore denominatore in
  if Int64.compare r (Int64.sub denominatore r) >= 0 then somma q 1L else q

let fattura_periodo ~giorni_periodo ~catalogo abbonamenti =
  if giorni_periodo < 28 || giorni_periodo > 31 then
    invalid_arg "durata del periodo non valida";
  let piani = Hashtbl.create (List.length catalogo) in
  List.iter (fun p ->
    if p.prezzo_mensile < 0L || p.aliquota_iva < 0L then
      invalid_arg "prezzo o aliquota negativi";
    if Hashtbl.mem piani p.id_piano then invalid_arg "piano duplicato";
    Hashtbl.add piani p.id_piano p
  ) catalogo;
  let verifica_piano = function
    | None -> ()
    | Some id -> if not (Hashtbl.mem piani id) then invalid_arg "piano inesistente"
  in
  let ids = Hashtbl.create (List.length abbonamenti) in
  let fattura a =
    if Hashtbl.mem ids a.id_abbonamento then invalid_arg "abbonamento duplicato";
    Hashtbl.add ids a.id_abbonamento ();
    if a.sconto < 0L || a.sconto > 10000L then invalid_arg "sconto non valido";
    verifica_piano a.piano_iniziale;
    let variazioni = List.sort (fun x y -> Int.compare x.giorno y.giorno) a.variazioni in
    let precedente = ref 0 in
    List.iter (fun v ->
      if v.giorno < 1 || v.giorno > giorni_periodo || v.giorno = !precedente then
        invalid_arg "giorno di variazione non valido o duplicato";
      precedente := v.giorno;
      verifica_piano v.nuovo_piano
    ) variazioni;
    let crea_riga id primo ultimo =
      let p = Hashtbl.find piani id in
      let giorni = ultimo - primo + 1 in
      let numeratore = prodotto (prodotto p.prezzo_mensile (Int64.of_int giorni))
          (Int64.sub 10000L a.sconto) in
      let imponibile = arrotonda numeratore (Int64.mul (Int64.of_int giorni_periodo) 10000L) in
      let iva = arrotonda (prodotto imponibile p.aliquota_iva) 10000L in
      { piano = id; primo_giorno = primo; ultimo_giorno = ultimo; giorni;
        imponibile; iva; totale = somma imponibile iva }
    in
    let aggiungi stato primo ultimo righe =
      match stato with
      | Some id when primo <= ultimo -> crea_riga id primo ultimo :: righe
      | _ -> righe
    in
    let rec percorri stato primo righe = function
      | [] -> List.rev (aggiungi stato primo giorni_periodo righe)
      | v :: resto when v.nuovo_piano = stato -> percorri stato primo righe resto
      | v :: resto ->
          percorri v.nuovo_piano v.giorno (aggiungi stato primo (v.giorno - 1) righe) resto
    in
    let righe = percorri a.piano_iniziale 1 [] variazioni in
    let imponibile, iva, totale = List.fold_left (fun (i, v, t) r ->
      (somma i r.imponibile, somma v r.iva, somma t r.totale)
    ) (0L, 0L, 0L) righe in
    { abbonamento = a.id_abbonamento; righe; totale_imponibile = imponibile;
      totale_iva = iva; importo_da_pagare = totale }
  in
  List.map fattura abbonamenti
  |> List.sort (fun a b -> String.compare a.abbonamento b.abbonamento)
