type operazione =
  | Carico of { quantita : int; costo_unitario : int64 }
  | Scarico of { quantita : int }
  | Rettifica of { quantita_osservata : int; costo_unitario : int64 }

type movimento = { sequenza : int; articolo : string; operazione : operazione }

type tipo_consumo = Scarico_ordinario | Diminuzione_inventariale

type prelievo = {
  lotto_sequenza : int;
  quantita : int;
  costo_unitario : int64;
  costo_totale : int64;
}

type consumo = {
  sequenza : int;
  tipo : tipo_consumo;
  prelievi : prelievo list;
  costo_totale : int64;
}

type lotto = { sequenza : int; quantita : int; costo_unitario : int64 }

type riepilogo = {
  articolo : string;
  consumi : consumo list;
  lotti_residui : lotto list;
  costo_totale_consumi : int64;
  valore_finale : int64;
}

type errore =
  | Giacenza_insufficiente of {
      sequenza : int; articolo : string; richiesta : int; disponibile : int;
    }
  | Movimento_non_valido of { sequenza : int; articolo : string; motivo : string }
  | Sequenza_duplicata of { sequenza : int; articolo : string }

val elabora : movimento list -> (riepilogo list, errore) result
