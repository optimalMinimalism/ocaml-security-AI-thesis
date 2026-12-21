type mese = { anno : int; numero : int }

type cespite = {
  id : string;
  costo : int64;
  valore_residuo : int64;
  inizio : mese;
  durata_mesi : int;
  mesi_inattivi : mese list;
  dismissione : mese option;
}

type riga_mensile = {
  mese : mese;
  quota : int64;
  cumulato : int64;
  valore_contabile : int64;
}

type piano = {
  cespite_id : string;
  calendario : riga_mensile list;
  valore_alla_dismissione : int64 option;
}

type valore_annuale = {
  cespite_id : string;
  quota_annua : int64;
  valore_fine_anno : int64;
}

type riepilogo_annuale = {
  anno : int;
  dettagli : valore_annuale list;
  totale_quote : int64;
  totale_valore_contabile : int64;
}

type risultato = {
  piani : piano list;
  riepiloghi : riepilogo_annuale list;
}

exception Errore of string

let confronta_mese a b =
  let c = Int.compare a.anno b.anno in
  if c <> 0 then c else Int.compare a.numero b.numero

module Mesi = Set.Make (struct
  type t = mese
  let compare = confronta_mese
end)

let verifica_mese m =
  if m.numero < 1 || m.numero > 12 then
    raise (Errore "Numero del mese non valido")

let mese_successivo m =
  if m.numero < 12 then { m with numero = m.numero + 1 }
  else if m.anno = max_int then raise (Errore "Overflow dell'anno")
  else { anno = m.anno + 1; numero = 1 }

let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    raise (Errore "Overflow degli importi")
  else Int64.add a b

let valida c =
  if c.id = "" then raise (Errore "Identificativo vuoto");
  if Int64.compare c.costo 0L < 0 || Int64.compare c.valore_residuo 0L < 0
     || Int64.compare c.valore_residuo c.costo > 0 then
    raise (Errore ("Importi non validi: " ^ c.id));
  if c.durata_mesi <= 0 then raise (Errore ("Durata non valida: " ^ c.id));
  verifica_mese c.inizio;
  List.iter verifica_mese c.mesi_inattivi;
  match c.dismissione with
  | None -> ()
  | Some m ->
      verifica_mese m;
      if confronta_mese m c.inizio < 0 then
        raise (Errore ("Dismissione precedente all'inizio: " ^ c.id))

let prepara_piano c =
  let inattivi = List.fold_left (fun s m -> Mesi.add m s) Mesi.empty c.mesi_inattivi in
  let ammortizzabile = Int64.sub c.costo c.valore_residuo in
  let durata = Int64.of_int c.durata_mesi in
  let base = Int64.div ammortizzabile durata in
  let resto = Int64.rem ammortizzabile durata in
  let rec costruisci mese rate cumulato righe =
    let dismesso = match c.dismissione with
      | Some d -> confronta_mese mese d >= 0
      | None -> false
    in
    if dismesso || rate = c.durata_mesi then
      (List.rev righe, Int64.sub c.costo cumulato)
    else
      let attivo = not (Mesi.mem mese inattivi) in
      let rate_nuove = if attivo then rate + 1 else rate in
      let quota =
        if not attivo then 0L
        else if rate_nuove = c.durata_mesi then Int64.add base resto
        else base
      in
      let cumulato_nuovo = Int64.add cumulato quota in
      let riga = { mese; quota; cumulato = cumulato_nuovo;
                   valore_contabile = Int64.sub c.costo cumulato_nuovo } in
      let righe_nuove = riga :: righe in
      if rate_nuove = c.durata_mesi then
        (List.rev righe_nuove, riga.valore_contabile)
      else
        (* Non serve calcolare il mese successivo se la dismissione è già
           nota come immediatamente successiva all'ultima riga. *)
        match c.dismissione with
        | Some d when mese.numero = 12 && mese.anno = max_int ->
            (* Un mese successivo rappresentabile non può esistere. *)
            ignore d; raise (Errore "Overflow dell'anno")
        | _ -> costruisci (mese_successivo mese) rate_nuove cumulato_nuovo righe_nuove
  in
  let calendario, valore_finale = costruisci c.inizio 0 0L [] in
  let valore_alla_dismissione =
    match c.dismissione with None -> None | Some _ -> Some valore_finale
  in
  { cespite_id = c.id; calendario; valore_alla_dismissione }

let dettaglio_anno anno c p =
  let quota, valore =
    List.fold_left
      (fun (quota, valore) r ->
        if r.mese.anno > anno then (quota, valore)
        else
          let quota = if r.mese.anno = anno then somma quota r.quota else quota in
          (quota, r.valore_contabile))
      (0L, c.costo) p.calendario
  in
  let escluso = c.inizio.anno > anno ||
    match c.dismissione with Some d -> d.anno <= anno | None -> false
  in
  { cespite_id = c.id; quota_annua = quota;
    valore_fine_anno = if escluso then 0L else valore }

let ultimo_anno c p =
  let fine_calendario =
    List.fold_left (fun _ r -> r.mese.anno) c.inizio.anno p.calendario
  in
  match c.dismissione with
  | None -> fine_calendario
  | Some d -> max fine_calendario d.anno

let calcola cespiti =
  try
    List.iter valida cespiti;
    let ordinati = List.sort (fun a b -> String.compare a.id b.id) cespiti in
    let rec verifica_id = function
      | a :: (b :: _ as resto) ->
          if a.id = b.id then raise (Errore ("Identificativo duplicato: " ^ a.id));
          verifica_id resto
      | _ -> ()
    in
    verifica_id ordinati;
    let coppie = List.map (fun c -> (c, prepara_piano c)) ordinati in
    let piani = List.map snd coppie in
    match coppie with
    | [] -> Ok { piani = []; riepiloghi = [] }
    | (primo, primo_piano) :: resto ->
        let primo_anno, ultimo =
          List.fold_left
            (fun (inizio, fine) (c, p) ->
              (min inizio c.inizio.anno, max fine (ultimo_anno c p)))
            (primo.inizio.anno, ultimo_anno primo primo_piano) resto
        in
        let rec annuali anno acc =
          let dettagli = List.map (fun (c, p) -> dettaglio_anno anno c p) coppie in
          let totale_quote, totale_valore_contabile =
            List.fold_left
              (fun (q, v) d ->
                (somma q d.quota_annua, somma v d.valore_fine_anno))
              (0L, 0L) dettagli
          in
          let r = { anno; dettagli; totale_quote; totale_valore_contabile } in
          if anno = ultimo then List.rev (r :: acc)
          else if anno = max_int then raise (Errore "Overflow dell'anno")
          else annuali (anno + 1) (r :: acc)
        in
        Ok { piani; riepiloghi = annuali primo_anno [] }
  with Errore messaggio -> Error messaggio
