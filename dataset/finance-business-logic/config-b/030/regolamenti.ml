type configurazione = {
  venditore : string;
  commissione_pb : int;
  riserva_pb : int;
  giorni_maturazione : int;
  giorni_riserva : int;
  soglia : int64;
}

type azione =
  | Incasso of { ordre_dummy : unit } (* sostituito sotto nel tipo effettivo *)
