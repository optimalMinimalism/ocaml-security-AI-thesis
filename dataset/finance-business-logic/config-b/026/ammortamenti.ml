type mese = { anno : int; numero : int }

let confronta_mesi (a : mese) (b : mese) =
  let c = Int.compare a.anno b.anno in
  if c <> 0 then c else Int.compare a.numero b.numero

module Mesi = Set.Make (struct
  type t = mese
  let compare = confronta_mesi
end)

module Identificativi = Set.Make (String)

type cespite = {
  identificativo : string;
  costo : int64;
  valore_residuo : int64;
  mese_iniziale : mese;
  durata_mesi : int;
  mesi_inattivi : Mesi.t;
  dismissione : mese option;
}

type riga_mensile = {
  mese : mese;
  quota : int64;
  ammortamento_cumulato : int64;
  valore_contabile : int64;
}

type piano = {
  identificativo : string;
  calendario : riga_mensile list;
  valore_alla_dismissione : int64 option;
}

type dettaglio_mensile = {
  identificativo : string;
  dettaglio : riga_mensile;
}

type riga_annuale_cespite = {
  identificativo : string;
  quota_annua : int64;
  valore_contabile_fine_anno : int64;
}

type riepilogo_annuale = {
  anno : int;
  cespiti : riga_annuale_cespite list;
  quota_totale : int64;
  valore_contabile_totale : int64;
}

type esito = {
  piani : piano list;
  dettaglio_mensile : dettaglio_mensile list;
  riepiloghi_annuali : riepilogo_annuale list;
}

type errore =
  | Dati_non_validi of string
  | Overflow_importi
  | Limite_calendario

type risultato = (esito, errore) result

exception Echec of errore

let invalide message = raise (Echec (Dati_non_validi message))

(* Les deux operandes sont toujours non negatifs. *)
let addition a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    raise (Echec Overflow_importi);
  Int64.add a b

let verifica_mese contesto (m : mese) =
  if m.anno < 1 || m.numero < 1 || m.numero > 12 then
    invalide (contesto ^ ": mese non valido")

let verifica cespiti =
  ignore
    (List.fold_left
       (fun identificativi (c : cespite) ->
         let errore motivo = invalide (c.identificativo ^ ": " ^ motivo) in
         if Identificativi.mem c.identificativo identificativi then
           errore "identificativo duplicato";
         if Int64.compare c.costo 0L < 0 then errore "costo negativo";
         if Int64.compare c.valore_residuo 0L < 0 then
           errore "valore residuo negativo";
         if Int64.compare c.valore_residuo c.costo > 0 then
           errore "valore residuo superiore al costo";
         if c.durata_mesi <= 0 then errore "durata non positiva";
         verifica_mese c.identificativo c.mese_iniziale;
         Mesi.iter (verifica_mese c.identificativo) c.mesi_inattivi;
         (match c.dismissione with
          | None -> ()
          | Some m ->
              verifica_mese c.identificativo m;
              if confronta_mesi m c.mese_iniziale < 0 then
                errore "dismissione precedente al mese iniziale");
         Identificativi.add c.identificativo identificativi)
       Identificativi.empty cespiti)

let mese_successivo (m : mese) : mese =
  if m.numero < 12 then { m with numero = m.numero + 1 }
  else if m.anno = max_int then raise (Echec Limite_calendario)
  else { anno = m.anno + 1; numero = 1 }

let crea_piano (c : cespite) : piano =
  let ammortizzabile = Int64.sub c.costo c.valore_residuo in
  let durata = Int64.of_int c.durata_mesi in
  let quota_base = Int64.div ammortizzabile durata in
  let resto = Int64.rem ammortizzabile durata in
  let rec genera mese quote_rimanenti cumulato acc =
    let dismesso =
      match c.dismissione with
      | None -> false
      | Some d -> confronta_mesi mese d >= 0
    in
    if quote_rimanenti = 0 || dismesso then
      (List.rev acc, cumulato)
    else
      let inattivo = Mesi.mem mese c.mesi_inattivi in
      let quota =
        if inattivo then 0L
        else if quote_rimanenti = 1 then addition quota_base resto
        else quota_base
      in
      let nuovo_cumulato = addition cumulato quota in
      let riga : riga_mensile = {
        mese;
        quota;
        ammortamento_cumulato = nuovo_cumulato;
        valore_contabile = Int64.sub c.costo nuovo_cumulato;
      } in
      let rimanenti =
        if inattivo then quote_rimanenti else quote_rimanenti - 1
      in
      if rimanenti = 0 then (List.rev (riga :: acc), nuovo_cumulato)
      else genera (mese_successivo mese) rimanenti nuovo_cumulato (riga :: acc)
  in
  let calendario, cumulato = genera c.mese_iniziale c.durata_mesi 0L [] in
  {
    identificativo = c.identificativo;
    calendario;
    valore_alla_dismissione =
      (match c.dismissione with
       | None -> None
       | Some _ -> Some (Int64.sub c.costo cumulato));
  }

let confronta_cespiti (a : cespite) (b : cespite) =
  let ordine = confronta_mesi a.mese_iniziale b.mese_iniziale in
  if ordine <> 0 then ordine
  else String.compare a.identificativo b.identificativo

let dettaglio_globale coppie =
  let righe =
    List.fold_left
      (fun acc ((c : cespite), (p : piano)) ->
        List.fold_left
          (fun acc (r : riga_mensile) ->
            ({ identificativo = c.identificativo; dettaglio = r }
             : dettaglio_mensile) :: acc)
          acc p.calendario)
      [] coppie
  in
  List.sort
    (fun (a : dettaglio_mensile) (b : dettaglio_mensile) ->
      let ordine = confronta_mesi a.dettaglio.mese b.dettaglio.mese in
      if ordine <> 0 then ordine
      else String.compare a.identificativo b.identificativo)
    righe

type stato_annuale = {
  bene : cespite;
  righe_restanti : riga_mensile list;
  valore_corrente : int64;
}

let riepiloghi coppie =
  match coppie with
  | [] -> []
  | ((primo : cespite), _) :: _ ->
      let ultimo_anno =
        List.fold_left
          (fun massimo ((c : cespite), (p : piano)) ->
            let massimo = max massimo c.mese_iniziale.anno in
            let massimo =
              match c.dismissione with
              | None -> massimo
              | Some d -> max massimo d.anno
            in
            List.fold_left
              (fun massimo (r : riga_mensile) -> max massimo r.mese.anno)
              massimo p.calendario)
          primo.mese_iniziale.anno coppie
      in
      let stati =
        List.rev
          (List.fold_left
             (fun acc ((c : cespite), (p : piano)) ->
               { bene = c; righe_restanti = p.calendario;
                 valore_corrente = c.costo } :: acc)
             [] coppie)
      in
      let rec consuma anno righe quota valore =
        match righe with
        | (r : riga_mensile) :: altre when r.mese.anno = anno ->
            consuma anno altre (addition quota r.quota) r.valore_contabile
        | _ -> (righe, quota, valore)
      in
      let rec anni anno stati acc =
        let nuovi_stati, dettagli, quota_totale, valore_contabile_totale =
          List.fold_left
            (fun (stati_acc, dettagli_acc, quote, valori) stato ->
              let c = stato.bene in
              let righe_restanti, quota_annua, valore_corrente =
                consuma anno stato.righe_restanti 0L stato.valore_corrente
              in
              let escluso =
                anno < c.mese_iniziale.anno ||
                (match c.dismissione with
                 | None -> false
                 | Some d -> anno >= d.anno)
              in
              let valore_contabile_fine_anno =
                if escluso then 0L else valore_corrente
              in
              let dettaglio : riga_annuale_cespite = {
                identificativo = c.identificativo;
                quota_annua;
                valore_contabile_fine_anno;
              } in
              ({ bene = c; righe_restanti; valore_corrente } :: stati_acc,
               dettaglio :: dettagli_acc,
               addition quote quota_annua,
               addition valori valore_contabile_fine_anno))
            ([], [], 0L, 0L) stati
        in
        let cespiti =
          List.sort
            (fun (a : riga_annuale_cespite) (b : riga_annuale_cespite) ->
              String.compare a.identificativo b.identificativo)
            dettagli
        in
        let riga : riepilogo_annuale = {
          anno; cespiti; quota_totale; valore_contabile_totale;
        } in
        if anno = ultimo_anno then List.rev (riga :: acc)
        else anni (anno + 1) (List.rev nuovi_stati) (riga :: acc)
      in
      anni primo.mese_iniziale.anno stati []

let calcola cespiti : risultato =
  try
    verifica cespiti;
    let ordinati = List.sort confronta_cespiti cespiti in
    let coppie =
      List.rev
        (List.fold_left (fun acc c -> (c, crea_piano c) :: acc) [] ordinati)
    in
    let piani = List.rev (List.fold_left (fun acc (_, p) -> p :: acc) [] coppie) in
    let dettaglio_mensile = dettaglio_globale coppie in
    let riepiloghi_annuali = riepiloghi coppie in
    Ok { piani; dettaglio_mensile; riepiloghi_annuali }
  with Echec errore -> Error errore
