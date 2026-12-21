type operazione =
  | Carico of { quantita : int; costo_unitario : int64 }
  | Scarico of { quantita : int }
  | Rettifica of { quantita_osservata : int; costo_unitario : int64 }

type movimento = {
  sequenza : int;
  articolo : string;
  operazione : operazione;
}

type lotto = {
  sequenza_origine : int;
  quantita : int;
  costo_unitario : int64;
}

type prelievo = {
  sequenza_lotto : int;
  quantita : int;
  costo_unitario : int64;
  costo : int64;
}

type tipo_consumo = Scarico_ordinario | Diminuzione_inventariale

type consumo = {
  sequenza_movimento : int;
  tipo : tipo_consumo;
  prelievi : prelievo list;
  costo : int64;
}

type riepilogo = {
  articolo : string;
  consumi : consumo list;
  lotti_residui : lotto list;
  costo_totale_scarichi : int64;
  costo_totale_diminuzioni : int64;
  costo_totale_consumi : int64;
  valore_finale_scorte : int64;
}

type motivo_errore =
  | Quantita_negativa
  | Costo_unitario_negativo
  | Sequenza_duplicata
  | Giacenza_insufficiente of { quantita_richiesta : int }

type errore = {
  sequenza : int;
  articolo : string;
  motivo : motivo_errore;
}

module Articoli = Map.Make (String)

type stato = {
  lotti : lotto list;
  consumi_rev : consumo list;
  scarichi : int64;
  diminuzioni : int64;
}

let vuoto = {
  lotti = [];
  consumi_rev = [];
  scarichi = 0L;
  diminuzioni = 0L;
}

let importo quantita costo_unitario =
  Int64.mul (Int64.of_int quantita) costo_unitario

let prelievo (lotto : lotto) quantita : prelievo = {
  sequenza_lotto = lotto.sequenza_origine;
  quantita;
  costo_unitario = lotto.costo_unitario;
  costo = importo quantita lotto.costo_unitario;
}

let costo_prelievi prelievi =
  List.fold_left (fun totale (p : prelievo) -> Int64.add totale p.costo)
    0L prelievi

(* Mantiene anche gli eventuali lotti di quantità zero. *)
let preleva quantita lotti =
  let rec ciclo restante zeri_rev prelievi_rev = function
    | lotti when restante = 0 ->
        Some (List.rev_append zeri_rev lotti, List.rev prelievi_rev)
    | [] -> None
    | (lotto : lotto) :: altri ->
        if lotto.quantita = 0 then
          ciclo restante (lotto :: zeri_rev) prelievi_rev altri
        else
          let presa = min restante lotto.quantita in
          let prelievi_rev = prelievo lotto presa :: prelievi_rev in
          let lotti =
            if presa = lotto.quantita then altri
            else { lotto with quantita = lotto.quantita - presa } :: altri
          in
          ciclo (restante - presa) zeri_rev prelievi_rev lotti
  in
  ciclo quantita [] [] lotti

(* Per mantenere una quantità osservata si conservano i lotti più recenti.
   La parte esclusa corrisponde esattamente al consumo FIFO. La scansione
   sottrae soltanto quantità limitate dal restante, senza sommare giacenze. *)
let ripartisci_rettifica osservata lotti =
  let rec ciclo restante residui prelievi = function
    | [] -> (restante, residui, prelievi)
    | (lotto : lotto) :: altri ->
        let mantenuta = min restante lotto.quantita in
        let tolta = lotto.quantita - mantenuta in
        let residui =
          if mantenuta > 0 || lotto.quantita = 0 then
            { lotto with quantita = mantenuta } :: residui
          else residui
        in
        let prelievi =
          if tolta > 0 then prelievo lotto tolta :: prelievi else prelievi
        in
        ciclo (restante - mantenuta) residui prelievi altri
  in
  ciclo osservata [] [] (List.rev lotti)

let registra sequenza tipo prelievi (stato : stato) =
  let costo = costo_prelievi prelievi in
  let consumo = { sequenza_movimento = sequenza; tipo; prelievi; costo } in
  let scarichi, diminuzioni =
    match tipo with
    | Scarico_ordinario -> Int64.add stato.scarichi costo, stato.diminuzioni
    | Diminuzione_inventariale ->
        stato.scarichi, Int64.add stato.diminuzioni costo
  in
  { stato with consumi_rev = consumo :: stato.consumi_rev;
               scarichi; diminuzioni }

let valida = function
  | Carico { quantita; costo_unitario } ->
      if quantita < 0 then Some Quantita_negativa
      else if costo_unitario < 0L then Some Costo_unitario_negativo
      else None
  | Scarico { quantita } ->
      if quantita < 0 then Some Quantita_negativa else None
  | Rettifica { quantita_osservata; costo_unitario } ->
      if quantita_osservata < 0 then Some Quantita_negativa
      else if costo_unitario < 0L then Some Costo_unitario_negativo
      else None

let applica (m : movimento) (stato : stato) =
  match m.operazione with
  | Carico { quantita; costo_unitario } ->
      let lotto = { sequenza_origine = m.sequenza; quantita; costo_unitario } in
      Ok { stato with lotti = stato.lotti @ [lotto] }
  | Scarico { quantita } ->
      (match preleva quantita stato.lotti with
       | None -> Error (Giacenza_insufficiente { quantita_richiesta = quantita })
       | Some (lotti, prelievi) ->
           Ok (registra m.sequenza Scarico_ordinario prelievi
                 { stato with lotti }))
  | Rettifica { quantita_osservata; costo_unitario } ->
      let mancante, lotti, prelievi =
        ripartisci_rettifica quantita_osservata stato.lotti
      in
      if mancante > 0 then
        let lotto = {
          sequenza_origine = m.sequenza;
          quantita = mancante;
          costo_unitario;
        } in
        Ok { stato with lotti = stato.lotti @ [lotto] }
      else if prelievi = [] then Ok stato
      else
        Ok (registra m.sequenza Diminuzione_inventariale prelievi
              { stato with lotti })

let riepiloga articolo (stato : stato) : riepilogo =
  let valore_finale_scorte =
    List.fold_left
      (fun totale (lotto : lotto) ->
        Int64.add totale (importo lotto.quantita lotto.costo_unitario))
      0L stato.lotti
  in
  {
    articolo;
    consumi = List.rev stato.consumi_rev;
    lotti_residui = stato.lotti;
    costo_totale_scarichi = stato.scarichi;
    costo_totale_diminuzioni = stato.diminuzioni;
    costo_totale_consumi = Int64.add stato.scarichi stato.diminuzioni;
    valore_finale_scorte;
  }

let elabora (movimenti : movimento list) : (riepilogo list, errore) result =
  let ordinati =
    List.sort
      (fun (a : movimento) (b : movimento) -> Int.compare a.sequenza b.sequenza)
      movimenti
  in
  let rec ciclo precedente articoli = function
    | [] ->
        Ok (List.map (fun (articolo, stato) -> riepiloga articolo stato)
              (Articoli.bindings articoli))
    | (m : movimento) :: altri ->
        let fallisci motivo =
          Error { sequenza = m.sequenza; articolo = m.articolo; motivo }
        in
        if precedente = Some m.sequenza then fallisci Sequenza_duplicata
        else
          match valida m.operazione with
          | Some motivo -> fallisci motivo
          | None ->
              let stato =
                match Articoli.find_opt m.articolo articoli with
                | Some stato -> stato
                | None -> vuoto
              in
              match applica m stato with
              | Error motivo -> fallisci motivo
              | Ok stato ->
                  ciclo (Some m.sequenza)
                    (Articoli.add m.articolo stato articoli) altri
  in
  ciclo None Articoli.empty ordinati
