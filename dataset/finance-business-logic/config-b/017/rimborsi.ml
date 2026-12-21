type trasferta = {
  id : string;
  dipendente : string;
  data : string;
  chilometri : int64;
}

type politica = {
  franchigia_mensile : int64;
  ampiezza_primo_scaglione : int64;
  tariffa_primo_scaglione : int64;
  tariffa_secondo_scaglione : int64;
  massimale_mensile : int64;
}

type dettaglio = {
  trasferta : trasferta;
  chilometri_in_franchigia : int64;
  chilometri_primo_scaglione : int64;
  chilometri_secondo_scaglione : int64;
  importo_teorico : int64;
  importo_riconosciuto : int64;
  importo_escluso : int64;
}

type rendiconto = {
  dipendente : string;
  mese : string;
  chilometri_totali : int64;
  chilometri_in_franchigia : int64;
  rimborso_teorico : int64;
  rimborso_riconosciuto : int64;
  dettagli : dettaglio list;
}

let verifica_non_negativo nome valore =
  if Int64.compare valore 0L < 0 then
    invalid_arg (nome ^ " deve essere non negativo")

let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    invalid_arg "overflow int64 nella somma";
  Int64.add a b

let prodotto a b =
  if b <> 0L && Int64.compare a (Int64.div Int64.max_int b) > 0 then
    invalid_arg "overflow int64 nel prodotto";
  Int64.mul a b

let minimo a b = if Int64.compare a b <= 0 then a else b

let data_valida data =
  let cifra i =
    let c = data.[i] in
    c >= '0' && c <= '9'
  in
  if String.length data <> 10 || data.[4] <> '-' || data.[7] <> '-' then
    false
  else if not (List.for_all cifra [0; 1; 2; 3; 5; 6; 8; 9]) then
    false
  else
    let numero inizio lunghezza =
      int_of_string (String.sub data inizio lunghezza)
    in
    let anno = numero 0 4 in
    let mese = numero 5 2 in
    let giorno = numero 8 2 in
    let bisestile =
      anno mod 400 = 0 || (anno mod 4 = 0 && anno mod 100 <> 0)
    in
    let giorni_mese =
      match mese with
      | 1 | 3 | 5 | 7 | 8 | 10 | 12 -> 31
      | 4 | 6 | 9 | 11 -> 30
      | 2 -> if bisestile then 29 else 28
      | _ -> 0
    in
    anno >= 1 && giorno >= 1 && giorno <= giorni_mese

module Gruppi = Map.Make (struct
  type t = string * string
  let compare = compare
end)

module Identificativi = Set.Make (String)

let calcola politica trasferte =
  List.iter (fun (nome, valore) -> verifica_non_negativo nome valore)
    [ ("franchigia_mensile", politica.franchigia_mensile);
      ("ampiezza_primo_scaglione", politica.ampiezza_primo_scaglione);
      ("tariffa_primo_scaglione", politica.tariffa_primo_scaglione);
      ("tariffa_secondo_scaglione", politica.tariffa_secondo_scaglione);
      ("massimale_mensile", politica.massimale_mensile) ];
  let _, gruppi =
    List.fold_left
      (fun (ids, gruppi) (t : trasferta) ->
        verifica_non_negativo "chilometri" t.chilometri;
        if not (data_valida t.data) then invalid_arg "data non valida";
        if Identificativi.mem t.id ids then
          invalid_arg "identificativo trasferta duplicato";
        let chiave = (t.dipendente, String.sub t.data 0 7) in
        let precedenti =
          match Gruppi.find_opt chiave gruppi with
          | None -> []
          | Some xs -> xs
        in
        (Identificativi.add t.id ids, Gruppi.add chiave (t :: precedenti) gruppi))
      (Identificativi.empty, Gruppi.empty) trasferte
  in
  Gruppi.bindings gruppi
  |> List.map (fun ((dipendente, mese), trasferte_gruppo) ->
      let ordinate =
        List.sort
          (fun (a : trasferta) (b : trasferta) ->
            let c = String.compare a.data b.data in
            if c <> 0 then c else String.compare a.id b.id)
          trasferte_gruppo
      in
      let franchigia_residua = ref politica.franchigia_mensile in
      let primo_residuo = ref politica.ampiezza_primo_scaglione in
      let massimale_residuo = ref politica.massimale_mensile in
      let totale = ref 0L in
      let totale_franchigia = ref 0L in
      let totale_teorico = ref 0L in
      let totale_riconosciuto = ref 0L in
      let dettagli =
        List.map (fun (t : trasferta) ->
          let in_franchigia = minimo t.chilometri !franchigia_residua in
          franchigia_residua := Int64.sub !franchigia_residua in_franchigia;
          let rimborsabili = Int64.sub t.chilometri in_franchigia in
          let primo = minimo rimborsabili !primo_residuo in
          primo_residuo := Int64.sub !primo_residuo primo;
          let secondo = Int64.sub rimborsabili primo in
          let teorico =
            somma (prodotto primo politica.tariffa_primo_scaglione)
              (prodotto secondo politica.tariffa_secondo_scaglione)
          in
          let riconosciuto = minimo teorico !massimale_residuo in
          massimale_residuo := Int64.sub !massimale_residuo riconosciuto;
          totale := somma !totale t.chilometri;
          totale_franchigia := somma !totale_franchigia in_franchigia;
          totale_teorico := somma !totale_teorico teorico;
          totale_riconosciuto := somma !totale_riconosciuto riconosciuto;
          { trasferta = t;
            chilometri_in_franchigia = in_franchigia;
            chilometri_primo_scaglione = primo;
            chilometri_secondo_scaglione = secondo;
            importo_teorico = teorico;
            importo_riconosciuto = riconosciuto;
            importo_escluso = Int64.sub teorico riconosciuto }) ordinate
      in
      { dipendente; mese; chilometri_totali = !totale;
        chilometri_in_franchigia = !totale_franchigia;
        rimborso_teorico = !totale_teorico;
        rimborso_riconosciuto = !totale_riconosciuto;
        dettagli })
