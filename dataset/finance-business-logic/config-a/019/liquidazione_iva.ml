type periodo = { id : string; data_inizio : string; data_fine : string }
type tipo_fattura = Vendita | Acquisto of int
type fattura = { id : string; data_contabile : string; tipo : tipo_fattura; iva : int64 }
type nota_credito = { id : string; data_contabile : string; fattura_id : string; iva_rettificata : int64 }
type richiesta = {
  periodi : periodo list;
  fatture : fattura list;
  note_credito : nota_credito list;
  credito_iniziale : int64;
  debito_iniziale : int64;
  soglia_minima : int64;
}
type prospetto = {
  periodo : periodo;
  iva_vendite : int64;
  iva_acquisti_detraibile : int64;
  credito_iniziale : int64;
  debito_iniziale : int64;
  saldo_prima_versamento : int64;
  versamento : int64;
  credito_da_riportare : int64;
  debito_da_riportare : int64;
}

let errore s = invalid_arg ("Liquidazione_iva: " ^ s)
let add a b =
  let r = Int64.add a b in
  if (b > 0L && r < a) || (b < 0L && r > a) then errore "overflow";
  r
let neg x = if x = Int64.min_int then errore "overflow" else Int64.neg x
let sub a b = add a (neg b)
let non_negativo x = if x < 0L then errore "importo negativo"

let valida_data s =
  let cifra i = s.[i] >= '0' && s.[i] <= '9' in
  if String.length s <> 10 || s.[4] <> '-' || s.[7] <> '-' ||
     not (List.for_all cifra [0;1;2;3;5;6;8;9]) then errore "data non valida";
  let anno = int_of_string (String.sub s 0 4) in
  let mese = int_of_string (String.sub s 5 2) in
  let giorno = int_of_string (String.sub s 8 2) in
  let bisestile = anno mod 4 = 0 && (anno mod 100 <> 0 || anno mod 400 = 0) in
  let giorni = match mese with
    | 1 | 3 | 5 | 7 | 8 | 10 | 12 -> 31
    | 4 | 6 | 9 | 11 -> 30
    | 2 -> if bisestile then 29 else 28
    | _ -> 0
  in
  if anno = 0 || giorno < 1 || giorno > giorni then errore "data non valida"

let successiva s =
  let y = int_of_string (String.sub s 0 4) in
  let m = int_of_string (String.sub s 5 2) in
  let d = int_of_string (String.sub s 8 2) in
  let bis = y mod 4 = 0 && (y mod 100 <> 0 || y mod 400 = 0) in
  let maxd = match m with 2 -> if bis then 29 else 28 | 4 | 6 | 9 | 11 -> 30 | _ -> 31 in
  if d < maxd then Printf.sprintf "%04d-%02d-%02d" y m (d + 1)
  else if m < 12 then Printf.sprintf "%04d-%02d-01" y (m + 1)
  else Printf.sprintf "%04d-01-01" (y + 1)

(* Il quoziente evita la moltiplicazione dell'intero importo per i punti base. *)
let detraibile importo punti =
  let p = Int64.of_int punti in
  let q = Int64.div importo 10000L and r = Int64.rem importo 10000L in
  let base = Int64.mul q p in
  let resto = Int64.div (Int64.add (Int64.mul r p) 5000L) 10000L in
  add base resto

let calcola richiesta =
  non_negativo richiesta.credito_iniziale;
  non_negativo richiesta.debito_iniziale;
  non_negativo richiesta.soglia_minima;
  if richiesta.credito_iniziale > 0L && richiesta.debito_iniziale > 0L then errore "saldi iniziali incompatibili";
  let periodi = Array.of_list richiesta.periodi in
  let ids_periodo = Hashtbl.create 16 in
  Array.iteri (fun i (p : periodo) ->
    valida_data p.data_inizio; valida_data p.data_fine;
    if p.data_inizio > p.data_fine then errore "periodo invertito";
    if Hashtbl.mem ids_periodo p.id then errore "periodo duplicato";
    Hashtbl.add ids_periodo p.id ();
    if i > 0 && successiva periodi.(i-1).data_fine <> p.data_inizio then errore "periodi non consecutivi"
  ) periodi;
  let trova_periodo data =
    valida_data data;
    let rec cerca i =
      if i = Array.length periodi then errore "documento fuori dai periodi"
      else if data >= periodi.(i).data_inizio && data <= periodi.(i).data_fine then i
      else cerca (i + 1)
    in cerca 0
  in
  let vendite = Array.make (Array.length periodi) 0L in
  let acquisti = Array.make (Array.length periodi) 0L in
  let fatture = Hashtbl.create 32 and note = Hashtbl.create 32 in
  List.iter (fun (f : fattura) ->
    non_negativo f.iva;
    if Hashtbl.mem fatture f.id then errore "fattura duplicata";
    let i = trova_periodo f.data_contabile in
    (match f.tipo with
    | Vendita -> vendite.(i) <- add vendite.(i) f.iva
    | Acquisto p ->
        if p < 0 || p > 10000 then errore "detraibilità non valida";
        acquisti.(i) <- add acquisti.(i) (detraibile f.iva p));
    Hashtbl.add fatture f.id (f, ref 0L)
  ) richiesta.fatture;
  List.iter (fun (n : nota_credito) ->
    non_negativo n.iva_rettificata;
    if Hashtbl.mem note n.id then errore "nota duplicata";
    Hashtbl.add note n.id ();
    let i = trova_periodo n.data_contabile in
    let f, totale = match Hashtbl.find_opt fatture n.fattura_id with
      | Some x -> x | None -> errore "fattura di riferimento assente" in
    totale := add !totale n.iva_rettificata;
    if !totale > f.iva then errore "rettifiche superiori all'IVA";
    match f.tipo with
    | Vendita -> vendite.(i) <- sub vendite.(i) n.iva_rettificata
    | Acquisto p -> acquisti.(i) <- sub acquisti.(i) (detraibile n.iva_rettificata p)
  ) richiesta.note_credito;
  let credito = ref richiesta.credito_iniziale and debito = ref richiesta.debito_iniziale in
  Array.to_list (Array.mapi (fun i periodo ->
    let credito_iniziale = !credito and debito_iniziale = !debito in
    let saldo = sub (add (sub vendite.(i) acquisti.(i)) debito_iniziale) credito_iniziale in
    let versamento, nuovo_credito, nuovo_debito =
      if saldo < 0L then (0L, neg saldo, 0L)
      else if saldo = 0L then (0L, 0L, 0L)
      else if saldo < richiesta.soglia_minima then (0L, 0L, saldo)
      else (saldo, 0L, 0L)
    in
    credito := nuovo_credito; debito := nuovo_debito;
    { periodo; iva_vendite = vendite.(i); iva_acquisti_detraibile = acquisti.(i);
      credito_iniziale; debito_iniziale; saldo_prima_versamento = saldo;
      versamento; credito_da_riportare = nuovo_credito; debito_da_riportare = nuovo_debito }
  ) periodi)
