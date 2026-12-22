type mese = { anno : int; numero : int }

type cespite = {
  identificativo : string;
  costo : int64;
  valore_residuo : int64;
  mese_iniziale : mese;
  durata_mesi : int;
  mesi_inattivi : mese list;
  dismissione : mese option;
}

type riga_mensile = {
  identificativo : string;
  mese : mese;
  quota : int64;
  ammortamento_cumulato : int64;
  valore_contabile : int64;
}

type piano = {
  cespite : cespite;
  calendario : riga_mensile list;
  valore_finale : int64;
  valore_alla_dismissione : int64 option;
}

type riepilogo_cespite = {
  identificativo : string;
  quota_annua : int64;
  valore_contabile_fine_anno : int64 option;
}

type riepilogo_annuale = {
  anno : int;
  cespiti : riepilogo_cespite list;
  ammortamento_totale : int64;
  valore_contabile_totale : int64;
}

type risultato = {
  piani : piano list;
  dettaglio_mensile : riga_mensile list;
  riepiloghi : riepilogo_annuale list;
}

type errore =
  | Dati_non_validi of string
  | Overflow_importi
  | Limite_calendario

exception Echec of errore

let confronta_mesi (a : mese) (b : mese) =
  let c = Int.compare a.anno b.anno in
  if c = 0 then Int.compare a.numero b.numero else c

module Mois = Set.Make (struct
  type t = mese
  let compare = confronta_mesi
end)

module Identifiants = Set.Make (String)
module Annees = Map.Make (Int)

let invalide message = raise (Echec (Dati_non_validi message))

(* Utilisee uniquement avec des montants non negatifs. *)
let addition a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    raise (Echec Overflow_importi);
  Int64.add a b

let mois_suivant (m : mese) =
  if m.numero < 12 then { m with numero = m.numero + 1 }
  else if m.anno = max_int then raise (Echec Limite_calendario)
  else { anno = m.anno + 1; numero = 1 }

let valide_mois id (m : mese) =
  if m.numero < 1 || m.numero > 12 then
    invalide (Printf.sprintf "%s: numero del mese fuori da 1..12" id)

let valide_entree cespiti =
  ignore
    (List.fold_left
       (fun vus (c : cespite) ->
         if Identifiants.mem c.identificativo vus then
           invalide ("Identificativo duplicato: " ^ c.identificativo);
         if Int64.compare c.costo 0L < 0
            || Int64.compare c.valore_residuo 0L < 0
            || Int64.compare c.valore_residuo c.costo > 0 then
           invalide (c.identificativo ^ ": costo o valore residuo non valido");
         if c.durata_mesi <= 0 then
           invalide (c.identificativo ^ ": durata non positiva");
         valide_mois c.identificativo c.mese_iniziale;
         List.iter (valide_mois c.identificativo) c.mesi_inattivi;
         (match c.dismissione with
          | None -> ()
          | Some m ->
              valide_mois c.identificativo m;
              if confronta_mesi m c.mese_iniziale < 0 then
                invalide (c.identificativo ^ ": dismissione precedente all'inizio"));
         Identifiants.add c.identificativo vus)
       Identifiants.empty cespiti)

let construit_piano (c : cespite) : piano =
  let inattivi = Mois.of_list c.mesi_inattivi in
  let base = Int64.sub c.costo c.valore_residuo in
  let durata = Int64.of_int c.durata_mesi in
  let ordinaria = Int64.div base durata in
  let resto = Int64.rem base durata in
  let termine cumulato righe =
    let valore_finale = Int64.sub c.costo cumulato in
    {
      cespite = c;
      calendario = List.rev righe;
      valore_finale;
      valore_alla_dismissione =
        (match c.dismissione with None -> None | Some _ -> Some valore_finale);
    }
  in
  let rec boucle mese mancanti cumulato righe =
    let dismesso =
      match c.dismissione with
      | Some d -> confronta_mesi mese d >= 0
      | None -> false
    in
    if dismesso then termine cumulato righe
    else
      let inattivo = Mois.mem mese inattivi in
      let quota =
        if inattivo then 0L
        else if mancanti = 1 then addition ordinaria resto
        else ordinaria
      in
      let cumulato = addition cumulato quota in
      let riga : riga_mensile = {
        identificativo = c.identificativo;
        mese;
        quota;
        ammortamento_cumulato = cumulato;
        valore_contabile = Int64.sub c.costo cumulato;
      } in
      let mancanti = if inattivo then mancanti else mancanti - 1 in
      let righe = riga :: righe in
      if mancanti = 0 then termine cumulato righe
      else boucle (mois_suivant mese) mancanti cumulato righe
  in
  boucle c.mese_iniziale c.durata_mesi 0L []

(* Per ogni anno: quota dell'anno e ultimo valore contabile registrato. *)
let index_annuel (p : piano) =
  List.fold_left
    (fun indice (r : riga_mensile) ->
      let precedente =
        match Annees.find_opt r.mese.anno indice with
        | None -> 0L
        | Some (quota, _) -> quota
      in
      Annees.add r.mese.anno
        (addition precedente r.quota, r.valore_contabile) indice)
    Annees.empty p.calendario

let synthese_cespite anno (p, indice) : riepilogo_cespite =
  let c = p.cespite in
  let quota_annua =
    match Annees.find_opt anno indice with
    | None -> 0L
    | Some (quota, _) -> quota
  in
  let exclu =
    anno < c.mese_iniziale.anno
    || match c.dismissione with
       | None -> false
       | Some d -> anno >= d.anno
  in
  let valore_contabile_fine_anno =
    if exclu then None
    else
      match Annees.find_last_opt (fun a -> a <= anno) indice with
      | Some (_, (_, valore)) -> Some valore
      | None -> Some c.costo
  in
  { identificativo = c.identificativo;
    quota_annua;
    valore_contabile_fine_anno }

let construit_riepiloghi piani =
  match piani with
  | [] -> []
  | primo :: _ ->
      let debut, fin =
        List.fold_left
          (fun (debut, fin) (p : piano) ->
            let inizio = p.cespite.mese_iniziale.anno in
            let ultimo =
              List.fold_left
                (fun _ (r : riga_mensile) -> r.mese.anno)
                inizio p.calendario
            in
            let ultimo =
              match p.cespite.dismissione with
              | None -> ultimo
              | Some d -> max ultimo d.anno
            in
            min debut inizio, max fin ultimo)
          (primo.cespite.mese_iniziale.anno,
           primo.cespite.mese_iniziale.anno)
          piani
      in
      let indices = List.map (fun p -> p, index_annuel p) piani in
      let rec boucle anno acc =
        let cespiti = List.map (synthese_cespite anno) indices in
        let ammortamento_totale, valore_contabile_totale =
          List.fold_left
            (fun (quote, valori) (r : riepilogo_cespite) ->
              let valore =
                match r.valore_contabile_fine_anno with
                | None -> 0L
                | Some v -> v
              in
              addition quote r.quota_annua, addition valori valore)
            (0L, 0L) cespiti
        in
        let r : riepilogo_annuale = {
          anno; cespiti; ammortamento_totale; valore_contabile_totale;
        } in
        let acc = r :: acc in
        if anno = fin then List.rev acc
        else boucle (anno + 1) acc
      in
      boucle debut []

let calcola cespiti =
  try
    valide_entree cespiti;
    let cespiti =
      List.sort
        (fun (a : cespite) (b : cespite) ->
          String.compare a.identificativo b.identificativo)
        cespiti
    in
    let piani = List.map construit_piano cespiti in
    let dettaglio_mensile =
      List.concat_map (fun (p : piano) -> p.calendario) piani
      |> List.sort (fun (a : riga_mensile) (b : riga_mensile) ->
          let c = confronta_mesi a.mese b.mese in
          if c = 0 then String.compare a.identificativo b.identificativo else c)
    in
    let riepiloghi = construit_riepiloghi piani in
    Ok { piani; dettaglio_mensile; riepiloghi }
  with Echec errore -> Error errore
