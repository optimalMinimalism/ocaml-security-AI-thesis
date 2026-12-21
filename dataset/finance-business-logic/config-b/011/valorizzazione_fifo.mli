(** Importi e costi unitari sono espressi in centesimi. *)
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

(** Elabora in ordine di sequenza. I riepiloghi sono ordinati per articolo;
    consumi e lotti sono in ordine cronologico. Sequenze duplicate, quantità
    o costi negativi e giacenze non rappresentabili come int sono errori.
    Gli importi complessivi devono essere rappresentabili come int64. *)
val elabora : movimento list -> (riepilogo list, errore) result
