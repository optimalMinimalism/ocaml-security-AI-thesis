type centro = {
  codice : string;
  massimale : int64;
}

type costo = {
  id : string;
  importo : int64;
  pesi : (string * int64) list;
}

type quota = {
  centro : string;
  assegnato : int64;
}

type ripartizione = {
  id_costo : string;
  quote : quota list;
  non_allocato : int64;
}

type riepilogo = {
  codice_centro : string;
  totale : int64;
  residuo : int64;
}

type risultato = {
  ripartizioni : ripartizione list;
  riepiloghi : riepilogo list;
}

module Codes = Map.Make (String)
module Ids = Set.Make (String)

let erreur message = invalid_arg ("Riparto_costi: " ^ message)

let non_negatif nom x =
  if Int64.compare x 0L < 0 then erreur (nom ^ " negativo")

(* Gli operandi di queste due funzioni sono sempre non negativi. *)
let addition a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    erreur "overflow nella somma";
  Int64.add a b

let produit a b =
  if b <> 0L && Int64.compare a (Int64.div Int64.max_int b) > 0 then
    erreur "overflow nel prodotto";
  Int64.mul a b

type stato = {
  definizione : centro;
  mutable disponibile : int64;
}

type partecipante = {
  stato : stato;
  peso : int64;
  mutable quota_corrente : int64;
}

let accredita p importo =
  p.quota_corrente <- addition p.quota_corrente importo;
  p.stato.disponibile <- Int64.sub p.stato.disponibile importo

let ripartisci (centri : centro list) (costi : costo list) : risultato =
  let indice, stati_inversi =
    List.fold_left
      (fun (indice, stati) (c : centro) ->
        non_negatif "massimale" c.massimale;
        if Codes.mem c.codice indice then erreur "codice centro duplicato";
        let stato = { definizione = c; disponibile = c.massimale } in
        Codes.add c.codice stato indice, stato :: stati)
      (Codes.empty, []) centri
  in
  (* Validazione completa prima di iniziare le assegnazioni. *)
  let _ =
    List.fold_left
      (fun ids (c : costo) ->
        if Ids.mem c.id ids then erreur "identificativo costo duplicato";
        non_negatif "importo" c.importo;
        let _ =
          List.fold_left
            (fun visti (codice, peso) ->
              non_negatif "peso" peso;
              if not (Codes.mem codice indice) then
                erreur ("centro sconosciuto: " ^ codice);
              if Ids.mem codice visti then
                erreur "centro ripetuto nei pesi del costo";
              Ids.add codice visti)
            Ids.empty c.pesi
        in
        Ids.add c.id ids)
      Ids.empty costi
  in
  let elabora (c : costo) : ripartizione =
    let partecipanti =
      List.map
        (fun (codice, peso) ->
          { stato = Codes.find codice indice;
            peso;
            quota_corrente = 0L })
        c.pesi
    in
    let attivi =
      List.filter
        (fun p -> p.peso > 0L && p.stato.disponibile > 0L)
        partecipanti
    in
    let rec distribuisci restante attivi =
      if restante = 0L then 0L
      else
        match attivi with
        | [] -> restante
        | _ ->
            let somma_pesi =
              List.fold_left (fun s p -> addition s p.peso) 0L attivi
            in
            (* Confronto razionale esatto, prima di ogni arrotondamento. *)
            let saturi, altri =
              List.partition
                (fun p ->
                  Int64.compare
                    (produit restante p.peso)
                    (produit p.stato.disponibile somma_pesi) > 0)
                attivi
            in
            match saturi with
            | _ :: _ ->
                let nuovo_restante =
                  List.fold_left
                    (fun r p ->
                      let capacita = p.stato.disponibile in
                      accredita p capacita;
                      Int64.sub r capacita)
                    restante saturi
                in
                distribuisci nuovo_restante altri
            | [] ->
                let basi, graduatoria =
                  List.fold_left
                    (fun (somma, resti) p ->
                      let numeratore = produit restante p.peso in
                      let base = Int64.div numeratore somma_pesi in
                      let resto = Int64.rem numeratore somma_pesi in
                      accredita p base;
                      addition somma base, (p, resto) :: resti)
                    (0L, []) attivi
                in
                let graduatoria =
                  List.sort
                    (fun (p, r) (q, s) ->
                      let confronto = Int64.compare s r in
                      if confronto <> 0 then confronto
                      else String.compare
                        p.stato.definizione.codice
                        q.stato.definizione.codice)
                    graduatoria
                in
                let rec arrotonda mancanti = function
                  | _ when mancanti = 0L -> ()
                  | (p, resto) :: altri ->
                      (* Un resto positivo implica che il floor e' minore
                         della capacita' intera, quindi c'e' posto per 1. *)
                      if resto = 0L || p.stato.disponibile = 0L then
                        failwith "Riparto_costi: invariante dei resti violato";
                      accredita p 1L;
                      arrotonda (Int64.pred mancanti) altri
                  | [] ->
                      failwith "Riparto_costi: graduatoria insufficiente"
                in
                arrotonda (Int64.sub restante basi) graduatoria;
                0L
    in
    let non_allocato = distribuisci c.importo attivi in
    { id_costo = c.id;
      quote = List.map
        (fun p ->
          { centro = p.stato.definizione.codice;
            assegnato = p.quota_corrente })
        partecipanti;
      non_allocato }
  in
  (* Il fold rende esplicito l'ordine di elaborazione dei costi. *)
  let ripartizioni =
    List.rev
      (List.fold_left (fun acc c -> elabora c :: acc) [] costi)
  in
  let riepiloghi =
    List.map
      (fun s ->
        { codice_centro = s.definizione.codice;
          totale = Int64.sub s.definizione.massimale s.disponibile;
          residuo = s.disponibile })
      (List.rev stati_inversi)
  in
  { ripartizioni; riepiloghi }
