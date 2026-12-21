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
  costo_totale : int64;
}

type tipo_consumo = Scarico_ordinario | Diminuzione_inventariale

type consumo = {
  sequenza : int;
  tipo : tipo_consumo;
  prelievi : prelievo list;
  costo_totale : int64;
}

type riepilogo = {
  articolo : string;
  consumi : consumo list;
  lotti_residui : lotto list;
  costo_totale_consumi : int64;
  valore_finale_scorte : int64;
}

type errore = {
  sequenza : int;
  articolo : string;
  motivo : string;
}

module Articoli = Map.Make (String)

type stato = {
  lotti : lotto list;
  giacenza : int;
  consumi_rev : consumo list;
  costo_consumi : int64;
}

let vuoto = { lotti = []; giacenza = 0; consumi_rev = []; costo_consumi = 0L }

let importo quantita costo = Int64.mul (Int64.of_int quantita) costo

let aggiungi_lotto stato sequenza quantita costo_unitario =
  if quantita = 0 then stato
  else
    let lotto = { sequenza_origine = sequenza; quantita; costo_unitario } in
    { stato with lotti = stato.lotti @ [lotto]; giacenza = stato.giacenza + quantita }

let preleva lotti quantita =
  let rec ciclo lotti restante prelievi_rev totale =
    if restante = 0 then (lotti, List.rev prelievi_rev, totale)
    else
      match lotti with
      | [] -> failwith "Invariante FIFO violata"
      | lotto :: altri ->
          let q = min restante lotto.quantita in
          let costo_totale = importo q lotto.costo_unitario in
          let prelievo = {
            sequenza_lotto = lotto.sequenza_origine;
            quantita = q;
            costo_unitario = lotto.costo_unitario;
            costo_totale;
          } in
          let residui =
            if q = lotto.quantita then altri
            else { lotto with quantita = lotto.quantita - q } :: altri
          in
          ciclo residui (restante - q) (prelievo :: prelievi_rev)
            (Int64.add totale costo_totale)
  in
  ciclo lotti quantita [] 0L

let consuma stato sequenza tipo quantita =
  let lotti, prelievi, costo_totale = preleva stato.lotti quantita in
  let consumo = { sequenza; tipo; prelievi; costo_totale } in
  { lotti; giacenza = stato.giacenza - quantita;
    consumi_rev = consumo :: stato.consumi_rev;
    costo_consumi = Int64.add stato.costo_consumi costo_totale }

let errore (m : movimento) motivo =
  Error { sequenza = m.sequenza; articolo = m.articolo; motivo }

let applica (m : movimento) stato =
  match m.operazione with
  | Carico { quantita; costo_unitario } ->
      if quantita < 0 || costo_unitario < 0L then
        errore m "Quantità o costo unitario negativo"
      else if quantita > max_int - stato.giacenza then
        errore m "Giacenza non rappresentabile come int"
      else Ok (aggiungi_lotto stato m.sequenza quantita costo_unitario)
  | Scarico { quantita } ->
      if quantita < 0 then errore m "Quantità negativa"
      else if quantita > stato.giacenza then errore m "Giacenza insufficiente"
      else Ok (consuma stato m.sequenza Scarico_ordinario quantita)
  | Rettifica { quantita_osservata; costo_unitario } ->
      if quantita_osservata < 0 || costo_unitario < 0L then
        errore m "Quantità osservata o costo unitario negativo"
      else if quantita_osservata < stato.giacenza then
        Ok (consuma stato m.sequenza Diminuzione_inventariale
              (stato.giacenza - quantita_osservata))
      else if quantita_osservata > stato.giacenza then
        Ok (aggiungi_lotto stato m.sequenza
              (quantita_osservata - stato.giacenza) costo_unitario)
      else Ok stato

let elabora movimenti =
  let ordinati = List.sort (fun (a : movimento) (b : movimento) ->
      Int.compare a.sequenza b.sequenza) movimenti in
  let rec ciclo precedente stati = function
    | [] ->
        let riepiloghi = Articoli.bindings stati |> List.map (fun (articolo, stato) ->
          let valore_finale_scorte =
            List.fold_left (fun totale (lotto : lotto) ->
              Int64.add totale (importo lotto.quantita lotto.costo_unitario)) 0L stato.lotti
          in
          { articolo; consumi = List.rev stato.consumi_rev;
            lotti_residui = stato.lotti; costo_totale_consumi = stato.costo_consumi;
            valore_finale_scorte }) in
        Ok riepiloghi
    | (m : movimento) :: resto ->
        if precedente = Some m.sequenza then errore m "Sequenza duplicata"
        else
          let stato = match Articoli.find_opt m.articolo stati with
            | Some stato -> stato | None -> vuoto in
          match applica m stato with
          | Error e -> Error e
          | Ok stato -> ciclo (Some m.sequenza) (Articoli.add m.articolo stato stati) resto
  in
  ciclo None Articoli.empty ordinati
