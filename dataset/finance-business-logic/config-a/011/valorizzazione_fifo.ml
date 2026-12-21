type operazione =
  | Carico of { quantita : int; costo_unitario : int64 }
  | Scarico of { quantita : int }
  | Rettifica of { quantita_osservata : int; costo_unitario : int64 }

type movimento = { sequenza : int; articolo : string; operazione : operazione }
type tipo_consumo = Scarico_ordinario | Diminuzione_inventariale

type prelievo = {
  lotto_sequenza : int; quantita : int; costo_unitario : int64; costo_totale : int64;
}
type consumo = {
  sequenza : int; tipo : tipo_consumo; prelievi : prelievo list; costo_totale : int64;
}
type lotto = { sequenza : int; quantita : int; costo_unitario : int64 }
type riepilogo = {
  articolo : string; consumi : consumo list; lotti_residui : lotto list;
  costo_totale_consumi : int64; valore_finale : int64;
}
type errore =
  | Giacenza_insufficiente of {
      sequenza : int; articolo : string; richiesta : int; disponibile : int;
    }
  | Movimento_non_valido of { sequenza : int; articolo : string; motivo : string }
  | Sequenza_duplicata of { sequenza : int; articolo : string }

type stato = {
  lotti : lotto Queue.t;
  mutable giacenza : int;
  mutable consumi_rev : consumo list;
  mutable totale : int64;
}

let importo q costo = Int64.mul (Int64.of_int q) costo

let elabora movimenti =
  let ordinati = List.sort (fun a b -> Int.compare a.sequenza b.sequenza) movimenti in
  let stati = Hashtbl.create 16 in
  let stato articolo =
    match Hashtbl.find_opt stati articolo with
    | Some s -> s
    | None ->
        let s = { lotti = Queue.create (); giacenza = 0; consumi_rev = []; totale = 0L } in
        Hashtbl.add stati articolo s; s
  in
  let consuma s sequenza tipo quantita =
    let rec preleva restante acc totale =
      if restante = 0 then (List.rev acc, totale)
      else
        let lotto = Queue.take s.lotti in
        let q = min restante lotto.quantita in
        let costo = importo q lotto.costo_unitario in
        let p = { lotto_sequenza = lotto.sequenza; quantita = q;
                  costo_unitario = lotto.costo_unitario; costo_totale = costo } in
        if q < lotto.quantita then (
          let coda = Queue.create () in
          Queue.add { lotto with quantita = lotto.quantita - q } coda;
          Queue.transfer s.lotti coda;
          Queue.transfer coda s.lotti
        );
        preleva (restante - q) (p :: acc) (Int64.add totale costo)
    in
    let prelievi, costo_totale = preleva quantita [] 0L in
    s.giacenza <- s.giacenza - quantita;
    s.totale <- Int64.add s.totale costo_totale;
    s.consumi_rev <- { sequenza; tipo; prelievi; costo_totale } :: s.consumi_rev
  in
  let rec ciclo precedente = function
    | [] ->
        let risultati = Hashtbl.fold (fun articolo s acc ->
          let lotti_residui = Queue.fold (fun acc l -> l :: acc) [] s.lotti |> List.rev in
          let valore_finale = List.fold_left (fun v (l : lotto) ->
            Int64.add v (importo l.quantita l.costo_unitario)) 0L lotti_residui in
          { articolo; consumi = List.rev s.consumi_rev; lotti_residui;
            costo_totale_consumi = s.totale; valore_finale } :: acc) stati [] in
        Ok (List.sort (fun a b -> String.compare a.articolo b.articolo) risultati)
    | (m : movimento) :: resto ->
        if precedente = Some m.sequenza then
          Error (Sequenza_duplicata { sequenza = m.sequenza; articolo = m.articolo })
        else
          let invalido motivo = Error (Movimento_non_valido {
            sequenza = m.sequenza; articolo = m.articolo; motivo }) in
          let prosegui () = ciclo (Some m.sequenza) resto in
          match m.operazione with
          | Carico { quantita; costo_unitario } ->
              if quantita < 0 || costo_unitario < 0L then invalido "Quantità o costo negativo"
              else let s = stato m.articolo in
                if quantita > max_int - s.giacenza then invalido "Giacenza superiore a max_int"
                else (
                  if quantita > 0 then Queue.add { sequenza = m.sequenza; quantita; costo_unitario } s.lotti;
                  s.giacenza <- s.giacenza + quantita; prosegui ())
          | Scarico { quantita } ->
              if quantita < 0 then invalido "Quantità negativa"
              else let s = stato m.articolo in
                if quantita > s.giacenza then Error (Giacenza_insufficiente {
                  sequenza = m.sequenza; articolo = m.articolo; richiesta = quantita; disponibile = s.giacenza })
                else (consuma s m.sequenza Scarico_ordinario quantita; prosegui ())
          | Rettifica { quantita_osservata; costo_unitario } ->
              if quantita_osservata < 0 || costo_unitario < 0L then invalido "Quantità o costo negativo"
              else let s = stato m.articolo in
                if quantita_osservata < s.giacenza then
                  consuma s m.sequenza Diminuzione_inventariale (s.giacenza - quantita_osservata)
                else if quantita_osservata > s.giacenza then (
                  Queue.add { sequenza = m.sequenza; quantita = quantita_osservata - s.giacenza; costo_unitario } s.lotti;
                  s.giacenza <- quantita_osservata
                );
                prosegui ()
  in
  ciclo None ordinati
