(** Simulazione delle liquidazioni periodiche IVA.

    Gli importi sono espressi in centesimi. Le date devono essere stringhe
    ISO valide nel formato [YYYY-MM-DD]. I periodi devono essere ordinati,
    consecutivi e non sovrapposti; tutti i documenti devono ricadere in uno
    dei periodi. Gli identificativi delle fatture sono univoci, come quelli
    delle note di credito. Ogni nota deve riferirsi a una fattura presente e
    le rettifiche complessive di una fattura non devono superare la sua IVA.
    Gli importi di input sono non negativi e al massimo uno tra credito e
    debito iniziali può essere positivo. La detraibilità è compresa fra
    0 e 10000 punti base.

    Queste condizioni costituiscono precondizioni della funzione. I totali
    delle vendite e degli acquisti possono essere negativi quando le note di
    credito del periodo superano le fatture dello stesso lato. Se un calcolo
    intermedio o un risultato non è rappresentabile come [int64], la funzione
    solleva [Invalid_argument]. *)

type periodo = {
  id_periodo : string;
  data_inizio : string;
  data_fine : string;
}

type tipo_fattura =
  | Vendita
  | Acquisto of int

type fattura = {
  id_fattura : string;
  data_fattura : string;
  tipo : tipo_fattura;
  iva : int64;
}

type nota_credito = {
  id_nota : string;
  data_nota : string;
  fattura_riferimento : string;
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
  credito_iniziale_periodo : int64;
  debito_iniziale_periodo : int64;
  saldo_prima_versamento : int64;
  versamento : int64;
  credito_da_riportare : int64;
  debito_da_riportare : int64;
}

val calcola : richiesta -> prospetto list
