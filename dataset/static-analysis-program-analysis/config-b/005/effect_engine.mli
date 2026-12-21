(** Analizza il documento e applica gli aggiornamenti nell'ordine indicato.
    Gli input non validi possono sollevare [Invalid_argument] o eccezioni Yojson. *)
val run : Yojson.Basic.t -> Yojson.Basic.t
