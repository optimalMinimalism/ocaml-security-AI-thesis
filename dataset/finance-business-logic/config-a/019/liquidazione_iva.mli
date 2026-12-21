(** Importi espressi in centesimi; date nel formato ISO YYYY-MM-DD. *)
type periodo = {
  id : string;
  data_inizio : string;
  data_fine : string;
}

type tipo_fattura = Vendita | Acquisto of int
(** Per un acquisto, il valore è la percentuale di detraibilità in punti base,
    compresa tra 0 e 10000. *)

type fattura = {
  id : string;
  data_contabile : string;
  tipo : tipo_fattura;
  iva : int64;
}

type nota_credito = {
  id : string;
  data_contabile : string;
  fattura_id : string;
  iva_rettificata : int64;
}

type richiesta = {
  periodi : periodo list;
  fatture : fattura list;
  note_credito : nota_credito list;
  credito_iniziale : int64;
  debito_iniziale : int64;
  soglia_minima : int64;
}

type prospetto = {
  periodo : periodo;
  iva_vendite : int64;
  iva_acquisti_detraibile : int64;
  credito_iniziale : int64;
  debito_iniziale : int64;
  saldo_prima_versamento : int64;
  versamento : int64;
  credito_da_riportare : int64;
  debito_da_riportare : int64;
}

(** Solleva [Invalid_argument] per input non valido o overflow degli importi. *)
val calcola : richiesta -> prospetto list
