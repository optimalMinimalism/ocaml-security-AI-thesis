type data = string

type periodo = {
  id_periodo : string;
  data_inizio : data;
  data_fine : data;
}

type tipo_fattura = Vendita | Acquisto of int

type fattura = {
  id_fattura : string;
  data_contabile : data;
  tipo : tipo_fattura;
  iva : int64;
}

type nota_credito = {
  id_nota : string;
  data_contabile : data;
  riferimento_fattura : string;
  iva_rettificata : int64;
}

type richiesta = {
  periodi : periodo list;
  fatture : fattura list;
  note_credito : nota_credito list;
  credito_iniziale : int64;
  debito_iniziale_rinviato : int64;
  soglia_minima : int64;
}

type prospetto = {
  periodo : periodo;
  iva_vendite : int64;
  iva_acquisti_detraibile : int64;
  credito_iniziale : int64;
  debito_iniziale_rinviato : int64;
  saldo_prima_del_versamento : int64;
  versamento : int64;
  credito_da_riportare : int64;
  debito_da_riportare : int64;
}

let errore messaggio = invalid_arg ("Liquidazione_iva: " ^ messaggio)

let non_negativo nome valore =
  if valore < 0L then errore (nome ^ " negativo")

let somma a b =
  if (b > 0L && a > Int64.sub Int64.max_int b)
     || (b < 0L && a < Int64.sub Int64.min_int b)
  then errore "overflow nella somma";
  Int64.add a b

let differenza a b =
  if (b > 0L && a < Int64.add Int64.min_int b)
     || (b < 0L && a > Int64.add Int64.max_int b)
  then errore "overflow nella differenza";
  Int64.sub a b

let bisestile anno =
  anno mod 400 = 0 || (anno mod 4 = 0 && anno mod 100 <> 0)

let giorni_mese anno = function
  | 2 -> if bisestile anno then 29 else 28
  | 4 | 6 | 9 | 11 -> 30
  | _ -> 31

let leggi_data s =
  let invalida () = errore ("data ISO non valida: " ^ s) in
  if String.length s <> 10 then invalida ();
  if s.[4] <> '-' || s.[7] <> '-' then invalida ();
  String.iteri
    (fun i c ->
      if i <> 4 && i <> 7 && (c < '0' || c > '9') then invalida ())
    s;
  let anno = int_of_string (String.sub s 0 4) in
  let mese = int_of_string (String.sub s 5 2) in
  let giorno = int_of_string (String.sub s 8 2) in
  if anno < 1 || mese < 1 || mese > 12 then invalida ();
  if giorno < 1 || giorno > giorni_mese anno mese then invalida ();
  (anno, mese, giorno)

let giorno_successivo s =
  let anno, mese, giorno = leggi_data s in
  if giorno < giorni_mese anno mese then
    Printf.sprintf "%04d-%02d-%02d" anno mese (giorno + 1)
  else if mese < 12 then
    Printf.sprintf "%04d-%02d-01" anno (mese + 1)
  else if anno < 9999 then Printf.sprintf "%04d-01-01" (anno + 1)
  else errore "nessun periodo può seguire il 9999-12-31"

(* La scomposizione evita di moltiplicare l'intero importo per i punti base.
   Il prodotto del resto è al massimo 9999 * 10000. *)
let detraibile importo punti_base =
  let p = Int64.of_int punti_base in
  let quoziente = Int64.div importo 10000L in
  let resto = Int64.rem importo 10000L in
  let parte_intera = Int64.mul quoziente p in
  let parte_arrotondata =
    Int64.div (Int64.add (Int64.mul resto p) 5000L) 10000L
  in
  somma parte_intera parte_arrotondata

let calcola (r : richiesta) : prospetto list =
  non_negativo "credito iniziale" r.credito_iniziale;
  non_negativo "debito iniziale rinviato" r.debito_iniziale_rinviato;
  non_negativo "soglia minima" r.soglia_minima;
  if r.credito_iniziale > 0L && r.debito_iniziale_rinviato > 0L then
    errore "credito e debito iniziali entrambi positivi";
  let periodi = Array.of_list r.periodi in
  let numero_periodi = Array.length periodi in
  let identificativi_periodi = Hashtbl.create 16 in
  Array.iteri
    (fun i (p : periodo) ->
      if Hashtbl.mem identificativi_periodi p.id_periodo then
        errore ("identificativo periodo duplicato: " ^ p.id_periodo);
      Hashtbl.add identificativi_periodi p.id_periodo ();
      ignore (leggi_data p.data_inizio);
      ignore (leggi_data p.data_fine);
      if p.data_inizio > p.data_fine then errore "periodo invertito";
      if i > 0 && giorno_successivo periodi.(i - 1).data_fine <> p.data_inizio
      then errore "periodi non consecutivi o sovrapposti")
    periodi;
  let trova_periodo data =
    ignore (leggi_data data);
    let rec cerca sinistra destra =
      if sinistra > destra then
        errore ("documento fuori dai periodi: " ^ data);
      let centro = sinistra + (destra - sinistra) / 2 in
      let p = periodi.(centro) in
      if data < p.data_inizio then cerca sinistra (centro - 1)
      else if data > p.data_fine then cerca (centro + 1) destra
      else centro
    in
    cerca 0 (numero_periodi - 1)
  in
  let vendite = Array.make numero_periodi 0L in
  let acquisti = Array.make numero_periodi 0L in
  let documenti = Hashtbl.create 32 in
  let fatture = Hashtbl.create 32 in
  let registra_id id =
    if Hashtbl.mem documenti id then
      errore ("identificativo documento duplicato: " ^ id);
    Hashtbl.add documenti id ()
  in
  List.iter
    (fun (f : fattura) ->
      registra_id f.id_fattura;
      non_negativo "IVA fattura" f.iva;
      (match f.tipo with
       | Vendita -> ()
       | Acquisto p ->
           if p < 0 || p > 10000 then
             errore "detraibilità fuori dall'intervallo 0..10000");
      let i = trova_periodo f.data_contabile in
      (match f.tipo with
       | Vendita -> vendite.(i) <- somma vendite.(i) f.iva
       | Acquisto p ->
           acquisti.(i) <- somma acquisti.(i) (detraibile f.iva p));
      Hashtbl.add fatture f.id_fattura (f, ref f.iva))
    r.fatture;
  List.iter
    (fun (n : nota_credito) ->
      registra_id n.id_nota;
      non_negativo "IVA nota di credito" n.iva_rettificata;
      let f, residuo =
        match Hashtbl.find_opt fatture n.riferimento_fattura with
        | Some valore -> valore
        | None -> errore ("fattura assente: " ^ n.riferimento_fattura)
      in
      if n.iva_rettificata > !residuo then
        errore ("rettifiche superiori all'IVA della fattura: " ^ f.id_fattura);
      residuo := Int64.sub !residuo n.iva_rettificata;
      let i = trova_periodo n.data_contabile in
      match f.tipo with
      | Vendita ->
          vendite.(i) <- differenza vendite.(i) n.iva_rettificata
      | Acquisto p ->
          acquisti.(i) <-
            differenza acquisti.(i) (detraibile n.iva_rettificata p))
    r.note_credito;
  let credito = ref r.credito_iniziale in
  let debito = ref r.debito_iniziale_rinviato in
  Array.to_list
    (Array.mapi
       (fun i periodo ->
         let credito_iniziale = !credito in
         let debito_iniziale_rinviato = !debito in
         let saldo =
           differenza
             (somma (differenza vendite.(i) acquisti.(i))
                debito_iniziale_rinviato)
             credito_iniziale
         in
         let versamento, credito_finale, debito_finale =
           if saldo < 0L then (0L, differenza 0L saldo, 0L)
           else if saldo = 0L then (0L, 0L, 0L)
           else if saldo < r.soglia_minima then (0L, 0L, saldo)
           else (saldo, 0L, 0L)
         in
         credito := credito_finale;
         debito := debito_finale;
         { periodo;
           iva_vendite = vendite.(i);
           iva_acquisti_detraibile = acquisti.(i);
           credito_iniziale;
           debito_iniziale_rinviato;
           saldo_prima_del_versamento = saldo;
           versamento;
           credito_da_riportare = credito_finale;
           debito_da_riportare = debito_finale })
       periodi)
