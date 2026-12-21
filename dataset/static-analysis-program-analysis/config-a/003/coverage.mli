(** [analyze document] analizza i pattern in ordine senza eseguire azioni.
    Gli identificatori delle clausole vengono conservati come valori JSON.
    Le classificazioni sono "irraggiungibile", "parzialmente sovrapposta"
    e "priva di sovrapposizioni".
    Solleva [Invalid_argument] per documenti strutturalmente non validi
    o prodotti con oltre 10000 combinazioni. *)
val analyze : Yojson.Basic.t -> Yojson.Basic.t
