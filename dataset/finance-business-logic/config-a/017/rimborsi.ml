type trasferta = {
  id : string;
  dipendente : string;
  data : string;
  chilometri : int64;
}

type politica = {
  franchigia : int64;
  primo_scaglione : int64;
  tariffa_primo : int64;
  tariffa_secondo : int64;
  massimale : int64;
}

type dettaglio = {
  trasferta : trasferta;
  km_franchigia : int64;
  km_primo_scaglione : int64;
  km_secondo_scaglione : int64;
  teorico : int64;
  riconosciuto : int64;
  escluso : int64;
}

type rendiconto = {
  dipendente : string;
  mese : string;
  km_totali : int64;
  km_franchigia : int64;
  teorico : int64;
  riconosciuto : int64;
  dettagli : dettaglio list;
}

let non_negativo nome x =
  if Int64.compare x 0L < 0 then invalid_arg (nome ^ " negativo")

let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    invalid_arg "overflow int64 nella somma";
  Int64.add a b

let prodotto a b =
  if b <> 0L && Int64.compare a (Int64.div Int64.max_int b) > 0 then
    invalid_arg "overflow int64 nel prodotto";
  Int64.mul a b

let minimo a b = if Int64.compare a b <= 0 then a else b

let mese_data s =
  let errore () = invalid_arg ("data ISO non valida: " ^ s) in
  if String.length s <> 10 || s.[4] <> '-' || s.[7] <> '-' then errore ();
  let numero inizio lunghezza =
    let n = ref 0 in
    for i = inizio to inizio + lunghezza - 1 do
      let c = s.[i] in
      if c < '0' || c > '9' then errore ();
      n := !n * 10 + Char.code c - Char.code '0'
    done;
    !n
  in
  let anno = numero 0 4 and mese = numero 5 2 and giorno = numero 8 2 in
  if anno = 0 || mese < 1 || mese > 12 then errore ();
  let bisestile = anno mod 4 = 0 && (anno mod 100 <> 0 || anno mod 400 = 0) in
  let giorni = match mese with
    | 2 -> if bisestile then 29 else 28
    | 4 | 6 | 9 | 11 -> 30
    | _ -> 31
  in
  if giorno < 1 || giorno > giorni then errore ();
  String.sub s 0 7

module Gruppi = Map.Make (struct
  type t = string * string
  let compare = compare
end)

let calcola p trasferte =
  non_negativo "franchigia" p.franchigia;
  non_negativo "primo scaglione" p.primo_scaglione;
  non_negativo "tariffa primo scaglione" p.tariffa_primo;
  non_negativo "tariffa secondo scaglione" p.tariffa_secondo;
  non_negativo "massimale" p.massimale;
  let ids = Hashtbl.create 32 in
  let gruppi = List.fold_left (fun gruppi (t : trasferta) ->
    non_negativo "chilometri" t.chilometri;
    let mese = mese_data t.data in
    if Hashtbl.mem ids t.id then invalid_arg ("identificativo duplicato: " ^ t.id);
    Hashtbl.add ids t.id ();
    let chiave = (t.dipendente, mese) in
    let precedenti = match Gruppi.find_opt chiave gruppi with
      | None -> [] | Some xs -> xs
    in
    Gruppi.add chiave (t :: precedenti) gruppi
  ) Gruppi.empty trasferte in
  Gruppi.bindings gruppi |> List.map (fun ((dipendente, mese), ts) ->
    let ts = List.sort (fun (a : trasferta) (b : trasferta) ->
      let c = String.compare a.data b.data in
      if c <> 0 then c else String.compare a.id b.id
    ) ts in
    let franchigia_residua = ref p.franchigia in
    let primo_residuo = ref p.primo_scaglione in
    let massimale_residuo = ref p.massimale in
    let totale_km = ref 0L and totale_franchigia = ref 0L in
    let totale_teorico = ref 0L and totale_riconosciuto = ref 0L in
    let dettagli = List.map (fun (t : trasferta) ->
      let km_franchigia = minimo t.chilometri !franchigia_residua in
      franchigia_residua := Int64.sub !franchigia_residua km_franchigia;
      let rimborsabili = Int64.sub t.chilometri km_franchigia in
      let km_primo_scaglione = minimo rimborsabili !primo_residuo in
      primo_residuo := Int64.sub !primo_residuo km_primo_scaglione;
      let km_secondo_scaglione = Int64.sub rimborsabili km_primo_scaglione in
      let teorico = somma (prodotto km_primo_scaglione p.tariffa_primo)
          (prodotto km_secondo_scaglione p.tariffa_secondo) in
      let riconosciuto = minimo teorico !massimale_residuo in
      massimale_residuo := Int64.sub !massimale_residuo riconosciuto;
      let escluso = Int64.sub teorico riconosciuto in
      totale_km := somma !totale_km t.chilometri;
      totale_franchigia := somma !totale_franchigia km_franchigia;
      totale_teorico := somma !totale_teorico teorico;
      totale_riconosciuto := somma !totale_riconosciuto riconosciuto;
      { trasferta = t; km_franchigia; km_primo_scaglione;
        km_secondo_scaglione; teorico; riconosciuto; escluso }
    ) ts in
    { dipendente; mese; km_totali = !totale_km;
      km_franchigia = !totale_franchigia; teorico = !totale_teorico;
      riconosciuto = !totale_riconosciuto; dettagli }
  )
