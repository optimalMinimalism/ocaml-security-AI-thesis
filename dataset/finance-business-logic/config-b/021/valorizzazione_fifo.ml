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
  sequenza_lotto : int;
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
  sequenza : int;
  tipo : tipo_consumo;
  prelievi : prelievo list;
  costo : int64;
}

type riepilogo = {
  articolo : string;
  consumi : consumo list;
  lotti_residui : lotto list;
  costo_scarichi : int64;
  costo_diminuzioni : int64;
  costo_totale_consumi : int64;
  valore_finale : int64;
}

type motivo_errore =
  | Quantita_negativa
  | Costo_unitario_negativo
  | Sequenza_duplicata
  | Giacenza_insufficiente of { richiesta : int; disponibile : int }

type errore = {
  sequenza : int;
  articolo : string;
  motivo : motivo_errore;
}

module Articoli = Map.Make (String)
module Sequenze = Set.Make (Int)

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
  sequenza_lotto = lotto.sequenza_lotto;
  quantita;
  costo_unitario = lotto.costo_unitario;
  costo = importo quantita lotto.costo_unitario;
}

let somma_prelievi prelievi =
  List.fold_left (fun totale (p : prelievo) -> Int64.add totale p.costo)
    0L prelievi

let aggiungi_lotto lotti lotto =
  List.rev_append (List.rev lotti) [lotto]

(* Il resto e sempre compreso tra zero e la quantita richiesta.
   In caso di insufficienza non viene pubblicata alcuna modifica. *)
let preleva quantita lotti =
  let rec ciclo resto prelievi_rev = function
    | lotti when resto = 0 -> Ok (lotti, List.rev prelievi_rev)
    | [] -> Error (quantita - resto)
    | (lotto : lotto) :: altri ->
        let q = min resto lotto.quantita in
        let prelievi_rev =
          if q = 0 then prelievi_rev
          else prelievo lotto q :: prelievi_rev
        in
        if q = lotto.quantita then
          ciclo (resto - q) prelievi_rev altri
        else
          Ok ({ lotto with quantita = lotto.quantita - q } :: altri,
              List.rev prelievi_rev)
  in
  ciclo quantita [] lotti

(* Per mantenere una quantita osservata si conservano i lotti piu recenti.
   Il complemento e precisamente il consumo FIFO. Procedendo al contrario
   si evita di sommare le giacenze, anche quando superano max_int.
   I lotti a quantita zero vengono mantenuti: non generano prelievi. *)
let adegua osservata lotti =
  let rec ciclo da_conservare conservati prelievi = function
    | [] -> (da_conservare, conservati, prelievi)
    | (lotto : lotto) :: altri ->
        let tenuta = min da_conservare lotto.quantita in
        let tolta = lotto.quantita - tenuta in
        let conservati =
          if tenuta > 0 || lotto.quantita = 0 then
            { lotto with quantita = tenuta } :: conservati
          else conservati
        in
        let prelievi =
          if tolta = 0 then prelievi
          else prelievo lotto tolta :: prelievi
        in
        ciclo (da_conservare - tenuta) conservati prelievi altri
  in
  ciclo osservata [] [] (List.rev lotti)

let registra sequenza tipo prelievi stato =
  let costo = somma_prelievi prelievi in
  let consumo = { sequenza; tipo; prelievi; costo } in
  match tipo with
  | Scarico_ordinario ->
      { stato with
        consumi_rev = consumo :: stato.consumi_rev;
        scarichi = Int64.add stato.scarichi costo }
  | Diminuzione_inventariale ->
      { stato with
        consumi_rev = consumo :: stato.consumi_rev;
        diminuzioni = Int64.add stato.diminuzioni costo }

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

let applica (m : movimento) stato =
  match m.operazione with
  | Carico { quantita; costo_unitario } ->
      let lotto : lotto = {
        sequenza_lotto = m.sequenza; quantita; costo_unitario
      } in
      Ok { stato with lotti = aggiungi_lotto stato.lotti lotto }
  | Scarico { quantita } ->
      (match preleva quantita stato.lotti with
       | Error disponibile ->
           Error (Giacenza_insufficiente { richiesta = quantita; disponibile })
       | Ok (lotti, prelievi) ->
           Ok (registra m.sequenza Scarico_ordinario prelievi
                 { stato with lotti }))
  | Rettifica { quantita_osservata; costo_unitario } ->
      let aumento, lotti, prelievi = adegua quantita_osservata stato.lotti in
      if aumento > 0 then
        let lotto : lotto = {
          sequenza_lotto = m.sequenza;
          quantita = aumento;
          costo_unitario;
        } in
        Ok { stato with lotti = aggiungi_lotto lotti lotto }
      else if prelievi = [] then Ok stato
      else
        Ok (registra m.sequenza Diminuzione_inventariale prelievi
              { stato with lotti })

let riepiloga (articolo, stato) : riepilogo =
  let valore_finale =
    List.fold_left
      (fun totale (lotto : lotto) ->
        Int64.add totale (importo lotto.quantita lotto.costo_unitario))
      0L stato.lotti
  in
  {
    articolo;
    consumi = List.rev stato.consumi_rev;
    lotti_residui = stato.lotti;
    costo_scarichi = stato.scarichi;
    costo_diminuzioni = stato.diminuzioni;
    costo_totale_consumi = Int64.add stato.scarichi stato.diminuzioni;
    valore_finale;
  }

let elabora movimenti =
  let ordinati =
    List.stable_sort
      (fun (a : movimento) (b : movimento) -> Int.compare a.sequenza b.sequenza)
      movimenti
  in
  let rec ciclo viste stati = function
    | [] ->
        Ok (List.rev (List.rev_map riepiloga (Articoli.bindings stati)))
    | (m : movimento) :: altri ->
        let errore motivo = Error {
          sequenza = m.sequenza; articolo = m.articolo; motivo
        } in
        if Sequenze.mem m.sequenza viste then errore Sequenza_duplicata
        else
          match valida m.operazione with
          | Some motivo -> errore motivo
          | None ->
              let stato =
                match Articoli.find_opt m.articolo stati with
                | Some stato -> stato
                | None -> vuoto
              in
              match applica m stato with
              | Error motivo -> errore motivo
              | Ok nuovo ->
                  ciclo (Sequenze.add m.sequenza viste)
                    (Articoli.add m.articolo nuovo stati) altri
  in
  ciclo Sequenze.empty Articoli.empty ordinati
