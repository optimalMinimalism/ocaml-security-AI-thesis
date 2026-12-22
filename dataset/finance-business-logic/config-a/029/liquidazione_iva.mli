(** Simulazione delle sole regole operative indicate.
    Gli importi sono in centesimi; le percentuali in punti base (0..10000).
    Non sono richieste librerie esterne.

    [calcola] solleva [Invalid_argument] per input non valido o se un
    risultato aritmetico intermedio non è rappresentabile come [int64]. *)

type data = string

type periodo = {
  id_periodo : string;
  data_inizio : data;
  data_fine : data;
}

type tipo_fattura =
  | Vendita
  | Acquisto of int (** Percentuale di detraibilità in punti base. *)

type fattura = {
  id_fattura : string;
  data_contabile : data;
  tipo : tipo_fattura;
  iva : int64;
}

type nota_credito = {
  id_nota : string;
  data_contabile : data;
  riferimento_fattura : string;
  iva_rettificata : int64;
}

type richiesta = {
  periodi : periodo list;
  fatture : fattura list;
  note_credito : nota_credito list;
  credito_iniziale : int64;
  debito_iniziale_rinviato : int64;
  soglia_minima : int64;
}

type prospetto = {
  periodo : periodo;
  iva_vendite : int64;
  iva_acquisti_detraibile : int64;
  credito_iniziale : int64;
  debito_iniziale_rinviato : int64;
  saldo_prima_del_versamento : int64;
  versamento : int64;
  credito_da_riportare : int64;
  debito_da_riportare : int64;
}

(** Restituisce un prospetto per ogni periodo, nell'ordine fornito.
    Le note rettificano il proprio periodo usando il tipo e, per gli
    acquisti, la percentuale della fattura riferita. Ogni acquisto e ogni
    relativa nota sono arrotondati separatamente, con metà verso l'alto.

    Le date devono essere date gregoriane valide, in formato YYYY-MM-DD,
    con anno da 0001 a 9999. I periodi devono essere consecutivi.
    Gli identificativi dei periodi devono essere univoci; quelli dei
    documenti devono essere univoci nell'insieme di fatture e note.
    Una lista di periodi vuota è ammessa solo senza documenti. *)
val calcola : richiesta -> prospetto list
