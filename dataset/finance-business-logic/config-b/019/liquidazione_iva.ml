type periodo = {
  id_periodo : string;
  data_inizio : string;
  data_fine : string;
}

type tipo_fattura =
  | Vendita
  | Acquisto of int

type fattura = {
  id_fattura : string;
  data_fattura : string;
  tipo : tipo_fattura;
  iva : int64;
}

type nota_credito = {
  id_nota : string;
  data_nota : string;
  fattura_riferimento : string;
  iva_rettificata : int64;
}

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
  credito_iniziale_periodo : int64;
  debito_iniziale_periodo : int64;
  saldo_prima_versamento : int64;
  versamento : int64;
  credito_da_riportare : int64;
  debito_da_riportare : int64;
}

let overflow () = invalid_arg "Importo non rappresentabile come int64"

let somma a b =
  if (Int64.compare b 0L > 0 && Int64.compare a (Int64.sub Int64.max_int b) > 0)
     || (Int64.compare b 0L < 0 && Int64.compare a (Int64.sub Int64.min_int b) < 0)
  then overflow ();
  Int64.add a b

let sottrai a b =
  if (Int64.compare b 0L > 0 && Int64.compare a (Int64.add Int64.min_int b) < 0)
     || (Int64.compare b 0L < 0 && Int64.compare a (Int64.add Int64.max_int b) > 0)
  then overflow ();
  Int64.sub a b

(* Scomponendo l'importo prima della moltiplicazione si evita l'overflow
   del prodotto importo * punti_base, anche per importi molto grandi. *)
let detraibile importo punti_base =
  if Int64.compare importo 0L < 0 || punti_base < 0 || punti_base > 10000
  then invalid_arg "IVA o percentuale di detraibilita non valida";
  let base = 10000L in
  let p = Int64.of_int punti_base in
  let q = Int64.div importo base in
  let r = Int64.rem importo base in
  let parte_intera = Int64.mul q p in
  let resto_arrotondato = Int64.div (Int64.add (Int64.mul r p) 5000L) base in
  somma parte_intera resto_arrotondato

let calcola richiesta =
  if Int64.compare richiesta.credito_iniziale 0L < 0
     || Int64.compare richiesta.debito_iniziale 0L < 0
     || Int64.compare richiesta.soglia_minima 0L < 0
     || (Int64.compare richiesta.credito_iniziale 0L > 0
         && Int64.compare richiesta.debito_iniziale 0L > 0)
  then invalid_arg "Saldi iniziali o soglia non validi";
  let periodi = Array.of_list richiesta.periodi in
  let vendite = Array.make (Array.length periodi) 0L in
  let acquisti = Array.make (Array.length periodi) 0L in
  let trova_periodo data =
    let rec cerca i =
      if i = Array.length periodi then
        invalid_arg "Documento fuori dai periodi"
      else if String.compare data periodi.(i).data_inizio >= 0
              && String.compare data periodi.(i).data_fine <= 0
      then i
      else cerca (i + 1)
    in
    cerca 0
  in
  let fatture = Hashtbl.create (List.length richiesta.fatture) in
  List.iter
    (fun f ->
      if Int64.compare f.iva 0L < 0 || Hashtbl.mem fatture f.id_fattura then
        invalid_arg "Fattura non valida o identificativo duplicato";
      Hashtbl.add fatture f.id_fattura f;
      let i = trova_periodo f.data_fattura in
      match f.tipo with
      | Vendita -> vendite.(i) <- somma vendite.(i) f.iva
      | Acquisto p -> acquisti.(i) <- somma acquisti.(i) (detraibile f.iva p))
    richiesta.fatture;
  let note_viste = Hashtbl.create (List.length richiesta.note_credito) in
  let rettifiche = Hashtbl.create (List.length richiesta.fatture) in
  List.iter
    (fun n ->
      if Int64.compare n.iva_rettificata 0L < 0 || Hashtbl.mem note_viste n.id_nota then
        invalid_arg "Nota non valida o identificativo duplicato";
      Hashtbl.add note_viste n.id_nota ();
      let f =
        match Hashtbl.find_opt fatture n.fattura_riferimento with
        | Some f -> f
        | None -> invalid_arg "Fattura riferita dalla nota non presente"
      in
      let precedente =
        match Hashtbl.find_opt rettifiche f.id_fattura with
        | Some x -> x
        | None -> 0L
      in
      if Int64.compare n.iva_rettificata (Int64.sub f.iva precedente) > 0 then
        invalid_arg "Rettifiche superiori all'IVA della fattura";
      Hashtbl.replace rettifiche f.id_fattura (somma precedente n.iva_rettificata);
      let i = trova_periodo n.data_nota in
      match f.tipo with
      | Vendita -> vendite.(i) <- sottrai vendite.(i) n.iva_rettificata
      | Acquisto p ->
          acquisti.(i) <- sottrai acquisti.(i) (detraibile n.iva_rettificata p))
    richiesta.note_credito;
  let rec costruisci i credito debito accumulati =
    if i = Array.length periodi then List.rev accumulati
    else
      let saldo =
        sottrai (somma (sottrai vendite.(i) acquisti.(i)) debito) credito
      in
      let versamento, nuovo_credito, nuovo_debito =
        if Int64.compare saldo 0L < 0 then (0L, sottrai 0L saldo, 0L)
        else if Int64.compare saldo 0L = 0 then (0L, 0L, 0L)
        else if Int64.compare saldo richiesta.soglia_minima < 0 then (0L, 0L, saldo)
        else (saldo, 0L, 0L)
      in
      let prospetto = {
        periodo = periodi.(i);
        iva_vendite = vendite.(i);
        iva_acquisti_detraibile = acquisti.(i);
        credito_iniziale_periodo = credito;
        debito_iniziale_periodo = debito;
        saldo_prima_versamento = saldo;
        versamento;
        credito_da_riportare = nuovo_credito;
        debito_da_riportare = nuovo_debito;
      } in
      costruisci (i + 1) nuovo_credito nuovo_debito (prospetto :: accumulati)
  in
  costruisci 0 richiesta.credito_iniziale richiesta.debito_iniziale []
