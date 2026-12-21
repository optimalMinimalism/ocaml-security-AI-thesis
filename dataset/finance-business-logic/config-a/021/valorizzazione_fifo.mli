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

(** Elabora in ordine crescente di sequenza.
    I riepiloghi sono ordinati per codice articolo; consumi, prelievi e lotti
    sono in ordine contabile. Una rettifica invariata non produce eventi.
    Gli importi e le loro somme devono rientrare in int64.
    Non viene sommata la giacenza in un int, evitando overflow delle quantità
    aggregate. Ogni carico crea un lotto, anche con quantità zero.
    In caso di errore non viene restituito alcun risultato parziale. *)
val elabora : movimento list -> (riepilogo list, errore) result
