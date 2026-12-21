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
  codice_centro : string;
  assegnato : int64;
}

type ripartizione = {
  id_costo : string;
  quote : quota list;
  non_allocato : int64;
}

type riepilogo = {
  codice_centro : string;
  totale_assegnato : int64;
  capacita_residua : int64;
}

type risultato = {
  ripartizioni : ripartizione list;
  riepiloghi : riepilogo list;
}

type stato = {
  centro : centro;
  mutable residua : int64;
}

let ripartisci centri costi =
  let stati = Hashtbl.create (List.length centri) in
  let stati_ordinati =
    List.map
      (fun centro ->
        if Int64.compare centro.massimale 0L < 0 then
          invalid_arg "massimale negativo";
        if Hashtbl.mem stati centro.codice then
          invalid_arg "codice centro duplicato";
        let stato = { centro; residua = centro.massimale } in
        Hashtbl.add stati centro.codice stato;
        stato)
      centri
  in
  let ids = Hashtbl.create (List.length costi) in
  (* La validazione precede l'elaborazione dei costi. *)
  List.iter
    (fun costo ->
      if Hashtbl.mem ids costo.id then invalid_arg "id costo duplicato";
      Hashtbl.add ids costo.id ();
      if Int64.compare costo.importo 0L < 0 then
        invalid_arg "importo negativo";
      let visti = Hashtbl.create (List.length costo.pesi) in
      List.iter
        (fun (codice, peso) ->
          if Int64.compare peso 0L < 0 then invalid_arg "peso negativo";
          if Hashtbl.mem visti codice then invalid_arg "centro duplicato nel costo";
          Hashtbl.add visti codice ();
          if not (Hashtbl.mem stati codice) then
            invalid_arg "centro inesistente")
        costo.pesi)
    costi;
  let elabora costo =
    let assegnazioni = Hashtbl.create (List.length costo.pesi) in
    let assegna stato importo =
      if Int64.compare importo 0L > 0 then begin
        stato.residua <- Int64.sub stato.residua importo;
        let precedente =
          match Hashtbl.find_opt assegnazioni stato.centro.codice with
          | Some x -> x
          | None -> 0L
        in
        Hashtbl.replace assegnazioni stato.centro.codice
          (Int64.add precedente importo)
      end
    in
    let attivi =
      List.filter_map
        (fun (codice, peso) ->
          let stato = Hashtbl.find stati codice in
          if Int64.compare peso 0L > 0 && Int64.compare stato.residua 0L > 0
          then Some (stato, peso)
          else None)
        costo.pesi
    in
    let rec distribuisci restante attivi =
      if restante = 0L then 0L
      else match attivi with
      | [] -> restante
      | _ ->
          let somma_pesi =
            List.fold_left (fun s (_, p) -> Int64.add s p) 0L attivi
          in
          let saturi, altri =
            List.partition
              (fun (stato, peso) ->
                Int64.compare (Int64.mul restante peso)
                  (Int64.mul stato.residua somma_pesi) > 0)
              attivi
          in
          if saturi <> [] then begin
            let restante =
              List.fold_left
                (fun r (stato, _) ->
                  let quota = stato.residua in
                  assegna stato quota;
                  Int64.sub r quota)
                restante saturi
            in
            distribuisci restante altri
          end else begin
            let basi, somma_basi =
              List.fold_left
                (fun (acc, somma) (stato, peso) ->
                  let prodotto = Int64.mul restante peso in
                  let base = Int64.div prodotto somma_pesi in
                  let resto = Int64.rem prodotto somma_pesi in
                  ((stato, base, resto) :: acc, Int64.add somma base))
                ([], 0L) attivi
            in
            List.iter (fun (stato, base, _) -> assegna stato base) basi;
            let ordinati =
              List.sort
                (fun (a, _, ra) (b, _, rb) ->
                  let c = Int64.compare rb ra in
                  if c <> 0 then c
                  else String.compare a.centro.codice b.centro.codice)
                basi
            in
            let rec assegna_resti mancanti = function
              | _ when mancanti = 0L -> ()
              | [] -> failwith "invariante dei maggiori resti violata"
              | (stato, _, _) :: xs ->
                  if Int64.compare stato.residua 0L > 0 then begin
                    assegna stato 1L;
                    assegna_resti (Int64.sub mancanti 1L) xs
                  end else assegna_resti mancanti xs
            in
            assegna_resti (Int64.sub restante somma_basi) ordinati;
            0L
          end
    in
    let non_allocato = distribuisci costo.importo attivi in
    let quote =
      Hashtbl.fold
        (fun codice_centro assegnato acc ->
          { codice_centro; assegnato } :: acc)
        assegnazioni []
      |> List.sort (fun (a : quota) (b : quota) ->
             String.compare a.codice_centro b.codice_centro)
    in
    { id_costo = costo.id; quote; non_allocato }
  in
  let ripartizioni = List.map elabora costi in
  let riepiloghi =
    List.map
      (fun stato ->
        { codice_centro = stato.centro.codice;
          totale_assegnato = Int64.sub stato.centro.massimale stato.residua;
          capacita_residua = stato.residua })
      stati_ordinati
  in
  { ripartizioni; riepiloghi }
