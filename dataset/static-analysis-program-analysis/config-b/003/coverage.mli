(** Analizza la copertura senza eseguire azioni. Le combinazioni seguono
    l'ordine cartesiano: l'ultima colonna varia più velocemente.
    Gli input non validi possono sollevare Invalid_argument o
    Yojson.Basic.Util.Type_error. *)
val analyze : Yojson.Basic.t -> Yojson.Basic.t
