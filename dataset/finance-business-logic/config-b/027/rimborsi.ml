type politica = {
  franchigia_mensile_km : int64;
  primo_scaglione_km : int64;
  tariffa_primo_centesimi : int64;
  tariffa_secondo_centesimi : int64;
  massimale_mensile_centesimi : int64;
}

type trasferta = {
  id : string;
  dipendente : string;
  data : string;
  km : int64;
}

type dettaglio = {
  trasferta : trasferta;
  km_franchigia : int64;
  km_primo_scaglione : int64;
  km_secondo_scaglione : int64;
  importo_teorico_centesimi : int64;
  importo_riconosciuto_centesimi : int64;
  importo_escluso_centesimi : int64;
}

type rendiconto = {
  dipendente : string;
  mese : string;
  km_totali : int64;
  km_franchigia : int64;
  rimborso_teorico_centesimi : int64;
  rimborso_riconosciuto_centesimi : int64;
  dettagli : dettaglio list;
}

let errore messaggio = invalid_arg ("Rimborsi.calcola: " ^ messaggio)

let non_negativo nome valore =
  if Int64.compare valore 0L < 0 then errore (nome ^ " negativo")

(* Gli operandi di queste funzioni sono sempre non negativi. *)
let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    errore "overflow nella somma";
  Int64.add a b

let prodotto a b =
  if b <> 0L && Int64.compare a (Int64.div Int64.max_int b) > 0 then
    errore "overflow nel prodotto";
  Int64.mul a b

let minimo a b = if Int64.compare a b <= 0 then a else b

let valida_data s =
  let invalida () = errore ("data ISO non valida: " ^ s) in
  if String.length s <> 10 then invalida ();
  if s.[4] <> '-' || s.[7] <> '-' then invalida ();
  for i = 0 to 9 do
    if i <> 4 && i <> 7 && (s.[i] < '0' || s.[i] > '9') then
      invalida ()
  done;
  let anno = int_of_string (String.sub s 0 4) in
  let mese = int_of_string (String.sub s 5 2) in
  let giorno = int_of_string (String.sub s 8 2) in
  if anno = 0 || mese < 1 || mese > 12 then invalida ();
  let bisestile =
    anno mod 400 = 0 || (anno mod 4 = 0 && anno mod 100 <> 0)
  in
  let giorni =
    match mese with
    | 2 -> if bisestile then 29 else 28
    | 4 | 6 | 9 | 11 -> 30
    | _ -> 31
  in
  if giorno < 1 || giorno > giorni then invalida ()

module Gruppi = Map.Make (struct
  type t = string * string
  let compare = Stdlib.compare
end)

let confronta_trasferte (a : trasferta) (b : trasferta) =
  let c = String.compare a.data b.data in
  if c <> 0 then c else String.compare a.id b.id

let calcola_gruppo (p : politica) (dipendente, mese) trasferte =
  let ordinate = List.sort confronta_trasferte trasferte in
  let iniziale =
    (p.franchigia_mensile_km, p.primo_scaglione_km,
     p.massimale_mensile_centesimi, 0L, 0L, 0L, 0L, [])
  in
  let passo
      (franchigia_residua, primo_residuo, budget,
       totale_km, totale_franchigia, totale_teorico, totale_riconosciuto,
       dettagli_rev)
      (t : trasferta) =
    let franchigia = minimo t.km franchigia_residua in
    let rimborsabili = Int64.sub t.km franchigia in
    let primo = minimo rimborsabili primo_residuo in
    let secondo = Int64.sub rimborsabili primo in
    let teorico =
      somma
        (prodotto primo p.tariffa_primo_centesimi)
        (prodotto secondo p.tariffa_secondo_centesimi)
    in
    let riconosciuto = minimo teorico budget in
    let dettaglio = {
      trasferta = t;
      km_franchigia = franchigia;
      km_primo_scaglione = primo;
      km_secondo_scaglione = secondo;
      importo_teorico_centesimi = teorico;
      importo_riconosciuto_centesimi = riconosciuto;
      importo_escluso_centesimi = Int64.sub teorico riconosciuto;
    } in
    (Int64.sub franchigia_residua franchigia,
     Int64.sub primo_residuo primo,
     Int64.sub budget riconosciuto,
     somma totale_km t.km,
     somma totale_franchigia franchigia,
     somma totale_teorico teorico,
     somma totale_riconosciuto riconosciuto,
     dettaglio :: dettagli_rev)
  in
  let (_, _, _, km_totali, km_franchigia,
       rimborso_teorico_centesimi, rimborso_riconosciuto_centesimi,
       dettagli_rev) = List.fold_left passo iniziale ordinate in
  {
    dipendente;
    mese;
    km_totali;
    km_franchigia;
    rimborso_teorico_centesimi;
    rimborso_riconosciuto_centesimi;
    dettagli = List.rev dettagli_rev;
  }

let calcola (p : politica) (trasferte : trasferta list) : rendiconto list =
  List.iter (fun (nome, valore) -> non_negativo nome valore)
    [ "franchigia_mensile_km", p.franchigia_mensile_km;
      "primo_scaglione_km", p.primo_scaglione_km;
      "tariffa_primo_centesimi", p.tariffa_primo_centesimi;
      "tariffa_secondo_centesimi", p.tariffa_secondo_centesimi;
      "massimale_mensile_centesimi", p.massimale_mensile_centesimi ];
  let identificativi = Hashtbl.create 32 in
  let gruppi =
    List.fold_left
      (fun gruppi (t : trasferta) ->
        non_negativo ("km della trasferta " ^ t.id) t.km;
        valida_data t.data;
        if Hashtbl.mem identificativi t.id then
          errore ("identificativo duplicato: " ^ t.id);
        Hashtbl.add identificativi t.id ();
        let chiave = (t.dipendente, String.sub t.data 0 7) in
        let precedenti =
          match Gruppi.find_opt chiave gruppi with
          | None -> []
          | Some elenco -> elenco
        in
        Gruppi.add chiave (t :: precedenti) gruppi)
      Gruppi.empty trasferte
  in
  Gruppi.bindings gruppi
  |> List.rev_map (fun (chiave, elenco) -> calcola_gruppo p chiave elenco)
  |> List.rev
