type mese = { anno : int; numero : int }

type cespite = {
  id : string;
  costo : int64;
  valore_residuo : int64;
  inizio : mese;
  durata_mesi : int;
  inattivi : mese list;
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

type riepilogo_annuale = {
  anno : int;
  quota_totale : int64;
  valore_contabile_totale : int64;
}

type risultato = { piani : piano list; riepiloghi : riepilogo_annuale list }
type errore = Input_non_valido of string | Overflow of string

exception Errore of errore

let confronta_mese a b =
  let c = Int.compare a.anno b.anno in
  if c <> 0 then c else Int.compare a.numero b.numero

module Mesi = Set.Make (struct
  type t = mese
  let compare = confronta_mese
end)

let mese_valido m = m.numero >= 1 && m.numero <= 12

let successivo m =
  if m.numero < 12 then { m with numero = m.numero + 1 }
  else if m.anno = max_int then raise (Errore (Overflow "anno"))
  else { anno = m.anno + 1; numero = 1 }

let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    raise (Errore (Overflow "totale annuale"));
  Int64.add a b

let valida c =
  let invalido () = raise (Errore (Input_non_valido c.id)) in
  if c.id = "" || Int64.compare c.costo 0L < 0
     || Int64.compare c.valore_residuo 0L < 0
     || Int64.compare c.valore_residuo c.costo > 0
     || c.durata_mesi <= 0 || not (mese_valido c.inizio)
     || List.exists (fun m -> not (mese_valido m)) c.inattivi
  then invalido ();
  match c.dismissione with
  | Some m when not (mese_valido m) || confronta_mese m c.inizio < 0 -> invalido ()
  | _ -> ()

let costruisci c =
  let inattivi = List.fold_left (fun s m -> Mesi.add m s) Mesi.empty c.inattivi in
  let ammortizzabile = Int64.sub c.costo c.valore_residuo in
  let durata = Int64.of_int c.durata_mesi in
  let base = Int64.div ammortizzabile durata in
  let resto = Int64.rem ammortizzabile durata in
  let rec ciclo mese quote cumulato righe =
    match c.dismissione with
    | Some d when confronta_mese mese d >= 0 ->
        (List.rev righe, Some (Int64.sub c.costo cumulato))
    | _ when quote = c.durata_mesi ->
        (List.rev righe,
         Option.map (fun _ -> Int64.sub c.costo cumulato) c.dismissione)
    | _ ->
        let attivo = not (Mesi.mem mese inattivi) in
        let quota =
          if not attivo then 0L
          else if quote = c.durata_mesi - 1 then Int64.add base resto
          else base
        in
        let cumulato = Int64.add cumulato quota in
        let riga = { mese; quota; cumulato; valore_contabile = Int64.sub c.costo cumulato } in
        let quote = if attivo then quote + 1 else quote in
        if quote = c.durata_mesi then
          (List.rev (riga :: righe),
           Option.map (fun _ -> Int64.sub c.costo cumulato) c.dismissione)
        else ciclo (successivo mese) quote cumulato (riga :: righe)
  in
  let calendario, valore_alla_dismissione = ciclo c.inizio 0 0L [] in
  { cespite_id = c.id; calendario; valore_alla_dismissione }

let calcola cespiti =
  try
    List.iter valida cespiti;
    let cespiti = List.sort (fun a b -> String.compare a.id b.id) cespiti in
    let rec controlla = function
      | a :: (b :: _ as resto) ->
          if a.id = b.id then raise (Errore (Input_non_valido ("identificativo duplicato: " ^ a.id)));
          controlla resto
      | _ -> ()
    in
    controlla cespiti;
    let piani = List.map costruisci cespiti in
    match cespiti with
    | [] -> Ok { piani; riepiloghi = [] }
    | primo :: _ ->
        let inizio = List.fold_left (fun a c -> min a c.inizio.anno) primo.inizio.anno cespiti in
        let fine = List.fold_left2 (fun a c p ->
          let a = match c.dismissione with Some m -> max a m.anno | None -> a in
          List.fold_left (fun a r -> max a r.mese.anno) a p.calendario
        ) inizio cespiti piani in
        let stati = List.map2 (fun c p -> (c, ref p.calendario, ref c.costo)) cespiti piani in
        let rec anni anno acc =
          let quota = ref 0L and valore = ref 0L in
          List.iter (fun (c, righe, corrente) ->
            let rec consuma () = match !righe with
              | r :: resto when r.mese.anno <= anno ->
                  quota := somma !quota r.quota;
                  corrente := r.valore_contabile;
                  righe := resto;
                  consuma ()
              | _ -> ()
            in
            consuma ();
            let presente = c.inizio.anno <= anno &&
              (match c.dismissione with None -> true | Some d -> d.anno > anno) in
            if presente then valore := somma !valore !corrente
          ) stati;
          let r = { anno; quota_totale = !quota; valore_contabile_totale = !valore } in
          if anno = fine then List.rev (r :: acc)
          else anni (anno + 1) (r :: acc)
        in
        Ok { piani; riepiloghi = anni inizio [] }
  with Errore e -> Error e
