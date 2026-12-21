(** Analizza la fase iniziale e applica gli aggiornamenti nell'ordine indicato.
    Ogni invocazione mantiene uno stato indipendente. L'input deve rispettare
    i vincoli del formato descritto nel README. *)
val run : Yojson.Basic.t -> Yojson.Basic.t
