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

(** Elabora in ordine crescente di sequenza. I riepiloghi sono ordinati
    lessicograficamente per articolo; consumi, prelievi e lotti sono in
    ordine contabile/FIFO. Anche gli articoli con giacenza nulla compaiono.
    Gli importi complessivi devono rientrare in int64.
    Nessuna somma delle quantita dei lotti viene rappresentata con un int,
    quindi la giacenza complessiva puo anche superare max_int.
    Gli errori sono restituiti senza risultati parziali. *)
val elabora : movimento list -> (riepilogo list, errore) result
