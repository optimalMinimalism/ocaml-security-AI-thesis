type trasferta = {
  id : string;
  dipendente : string;
  data : string;
  km : int64;
}

type politica = {
  franchigia_mensile_km : int64;
  primo_scaglione_km : int64;
  tariffa_primo_centesimi : int64;
  tariffa_secondo_centesimi : int64;
  massimale_mensile_centesimi : int64;
}

type dettaglio = {
  trasferta : trasferta;
  km_franchigia : int64;
  km_primo_scaglione : int64;
  km_secondo_scaglione : int64;
  importo_teorico : int64;
  importo_riconosciuto : int64;
  escluso_dal_massimale : int64;
}

type rendiconto = {
  dipendente : string;
  mese : string;
  km_totali : int64;
  km_franchigia : int64;
  rimborso_teorico : int64;
  rimborso_riconosciuto : int64;
  dettagli : dettaglio list;
}

exception Overflow of string

module Identificativi = Set.Make (String)

module Gruppi = Map.Make (struct
  type t = string * string
  let compare = Stdlib.compare
end)

let non_negativo nome valore =
  if Int64.compare valore 0L < 0 then
    invalid_arg ("Rimborsi: valore negativo per " ^ nome)

(* Queste operazioni ricevono soltanto operandi non negativi. *)
let somma nome a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    raise (Overflow nome);
  Int64.add a b

let prodotto nome a b =
  if a = 0L || b = 0L then 0L
  else if Int64.compare a (Int64.div Int64.max_int b) > 0 then
    raise (Overflow nome)
  else Int64.mul a b

let minimo a b = if Int64.compare a b <= 0 then a else b

let valida_politica (p : politica) =
  non_negativo "franchigia_mensile_km" p.franchigia_mensile_km;
  non_negativo "primo_scaglione_km" p.primo_scaglione_km;
  non_negativo "tariffa_primo_centesimi" p.tariffa_primo_centesimi;
  non_negativo "tariffa_secondo_centesimi" p.tariffa_secondo_centesimi;
  non_negativo "massimale_mensile_centesimi" p.massimale_mensile_centesimi

let valida_data data =
  let errore () = invalid_arg ("Rimborsi: data non valida: " ^ data) in
  if String.length data <> 10 then errore ();
  if data.[4] <> '-' || data.[7] <> '-' then errore ();
  let cifra posizione =
    let c = data.[posizione] in
    if c < '0' || c > '9' then errore ();
    Char.code c - Char.code '0'
  in
  let anno =
    1000 * cifra 0 + 100 * cifra 1 + 10 * cifra 2 + cifra 3
  in
  let mese = 10 * cifra 5 + cifra 6 in
  let giorno = 10 * cifra 8 + cifra 9 in
  if anno < 1 || mese < 1 || mese > 12 then errore ();
  let bisestile =
    anno mod 400 = 0 || (anno mod 4 = 0 && anno mod 100 <> 0)
  in
  let giorni =
    match mese with
    | 2 -> if bisestile then 29 else 28
    | 4 | 6 | 9 | 11 -> 30
    | _ -> 31
  in
  if giorno < 1 || giorno > giorni then errore ()

let confronta_trasferte (a : trasferta) (b : trasferta) =
  let confronto = String.compare a.data b.data in
  if confronto <> 0 then confronto else String.compare a.id b.id

let calcola_gruppo (p : politica) (dipendente, mese) trasferte : rendiconto =
  let ordinate = List.sort confronta_trasferte trasferte in
  let franchigia_residua = ref p.franchigia_mensile_km in
  let primo_residuo = ref p.primo_scaglione_km in
  let massimale_residuo = ref p.massimale_mensile_centesimi in
  let km_totali = ref 0L in
  let km_franchigia_totali = ref 0L in
  let teorico_totale = ref 0L in
  let riconosciuto_totale = ref 0L in
  let dettagli_inversi =
    List.fold_left
      (fun dettagli (t : trasferta) ->
        let km_franchigia = minimo t.km !franchigia_residua in
        franchigia_residua := Int64.sub !franchigia_residua km_franchigia;
        let km_rimborsabili = Int64.sub t.km km_franchigia in
        let km_primo_scaglione = minimo km_rimborsabili !primo_residuo in
        primo_residuo := Int64.sub !primo_residuo km_primo_scaglione;
        let km_secondo_scaglione =
          Int64.sub km_rimborsabili km_primo_scaglione
        in
        let importo_primo =
          prodotto "importo primo scaglione"
            km_primo_scaglione p.tariffa_primo_centesimi
        in
        let importo_secondo =
          prodotto "importo secondo scaglione"
            km_secondo_scaglione p.tariffa_secondo_centesimi
        in
        let importo_teorico =
          somma "importo teorico trasferta" importo_primo importo_secondo
        in
        let importo_riconosciuto =
          minimo importo_teorico !massimale_residuo
        in
        massimale_residuo :=
          Int64.sub !massimale_residuo importo_riconosciuto;
        let escluso_dal_massimale =
          Int64.sub importo_teorico importo_riconosciuto
        in
        km_totali := somma "km totali mensili" !km_totali t.km;
        km_franchigia_totali :=
          somma "km franchigia mensili" !km_franchigia_totali km_franchigia;
        teorico_totale :=
          somma "rimborso teorico mensile" !teorico_totale importo_teorico;
        riconosciuto_totale :=
          somma "rimborso riconosciuto mensile"
            !riconosciuto_totale importo_riconosciuto;
        { trasferta = t;
          km_franchigia;
          km_primo_scaglione;
          km_secondo_scaglione;
          importo_teorico;
          importo_riconosciuto;
          escluso_dal_massimale } :: dettagli)
      [] ordinate
  in
  { dipendente;
    mese;
    km_totali = !km_totali;
    km_franchigia = !km_franchigia_totali;
    rimborso_teorico = !teorico_totale;
    rimborso_riconosciuto = !riconosciuto_totale;
    dettagli = List.rev dettagli_inversi }

let calcola (p : politica) (trasferte : trasferta list) : rendiconto list =
  valida_politica p;
  let _, gruppi =
    List.fold_left
      (fun (identificativi, gruppi) (t : trasferta) ->
        non_negativo "km trasferta" t.km;
        valida_data t.data;
        if Identificativi.mem t.id identificativi then
          invalid_arg ("Rimborsi: identificativo duplicato: " ^ t.id);
        let chiave = (t.dipendente, String.sub t.data 0 7) in
        let precedenti =
          match Gruppi.find_opt chiave gruppi with
          | None -> []
          | Some elenco -> elenco
        in
        (Identificativi.add t.id identificativi,
         Gruppi.add chiave (t :: precedenti) gruppi))
      (Identificativi.empty, Gruppi.empty) trasferte
  in
  List.map
    (fun (chiave, elenco) -> calcola_gruppo p chiave elenco)
    (Gruppi.bindings gruppi)
