type centro = { codice : string; massimale : int64 }
type costo = { id : string; importo : int64; pesi : (string * int64) list }
type quota = { codice_centro : string; importo : int64 }
type ripartizione = { id_costo : string; quote : quota list; non_allocato : int64 }
type riepilogo = { codice_centro : string; assegnato : int64; residuo : int64 }
type risultato = { ripartizioni : ripartizione list; riepiloghi : riepilogo list }

type stato = { centro : centro; mutable residuo : int64 }

let ripartisci centri costi =
  let stati = Hashtbl.create (List.length centri) in
  List.iter (fun (c : centro) ->
    if c.massimale < 0L then invalid_arg "massimale negativo";
    if Hashtbl.mem stati c.codice then invalid_arg "codice centro duplicato";
    Hashtbl.add stati c.codice { centro = c; residuo = c.massimale }
  ) centri;
  let ids = Hashtbl.create (List.length costi) in
  let elabora (c : costo) =
    if c.importo < 0L then invalid_arg "importo negativo";
    if Hashtbl.mem ids c.id then invalid_arg "id costo duplicato";
    Hashtbl.add ids c.id ();
    let visti = Hashtbl.create (List.length c.pesi) in
    let attivi = List.filter_map (fun (codice, peso) ->
      if peso < 0L then invalid_arg "peso negativo";
      if Hashtbl.mem visti codice then invalid_arg "centro duplicato nel costo";
      Hashtbl.add visti codice ();
      let stato = match Hashtbl.find_opt stati codice with
        | Some s -> s
        | None -> invalid_arg "centro sconosciuto"
      in
      if peso > 0L && stato.residuo > 0L then Some (stato, peso) else None
    ) c.pesi in
    let assegnazioni = Hashtbl.create (List.length c.pesi) in
    let assegna stato importo =
      if importo > 0L then begin
        stato.residuo <- Int64.sub stato.residuo importo;
        let codice = stato.centro.codice in
        let precedente = match Hashtbl.find_opt assegnazioni codice with Some x -> x | None -> 0L in
        Hashtbl.replace assegnazioni codice (Int64.add precedente importo)
      end
    in
    let rec distribuisci restante attivi =
      if restante = 0L || attivi = [] then restante
      else
        let totale_pesi = List.fold_left (fun acc (_, peso) -> Int64.add acc peso) 0L attivi in
        let saturi, altri = List.partition (fun (stato, peso) ->
          Int64.mul restante peso > Int64.mul stato.residuo totale_pesi
        ) attivi in
        if saturi <> [] then begin
          let restante = List.fold_left (fun r (stato, _) ->
            let capacita = stato.residuo in
            assegna stato capacita;
            Int64.sub r capacita
          ) restante saturi in
          distribuisci restante altri
        end else begin
          let calcoli = List.map (fun (stato, peso) ->
            let prodotto = Int64.mul restante peso in
            (stato, Int64.div prodotto totale_pesi, Int64.rem prodotto totale_pesi)
          ) attivi in
          let somma = List.fold_left (fun acc (_, base, _) -> Int64.add acc base) 0L calcoli in
          List.iter (fun (stato, base, _) -> assegna stato base) calcoli;
          let ordinati = List.sort (fun (s1, _, r1) (s2, _, r2) ->
            let confronto = Int64.compare r2 r1 in
            if confronto <> 0 then confronto else String.compare s1.centro.codice s2.centro.codice
          ) calcoli in
          let rec completa mancanti = function
            | _ when mancanti = 0L -> ()
            | [] -> failwith "resti insufficienti"
            | (stato, _, _) :: resto ->
                assegna stato 1L;
                completa (Int64.sub mancanti 1L) resto
          in
          completa (Int64.sub restante somma) ordinati;
          0L
        end
    in
    let non_allocato = distribuisci c.importo attivi in
    let quote = Hashtbl.fold (fun codice importo acc ->
      { codice_centro = codice; importo } :: acc
    ) assegnazioni [] |> List.sort (fun (a : quota) (b : quota) -> String.compare a.codice_centro b.codice_centro) in
    { id_costo = c.id; quote; non_allocato }
  in
  let ripartizioni = List.map elabora costi in
  let riepiloghi = List.map (fun (c : centro) ->
    let stato = Hashtbl.find stati c.codice in
    { codice_centro = c.codice; assegnato = Int64.sub c.massimale stato.residuo; residuo = stato.residuo }
  ) centri in
  { ripartizioni; riepiloghi }
