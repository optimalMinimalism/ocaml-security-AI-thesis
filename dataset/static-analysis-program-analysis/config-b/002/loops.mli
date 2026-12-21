(** Analizza un grafo di controllo. Gli identificatori sono stringhe.
    Solleva [Invalid_argument] se l'input non rispetta lo schema. *)
val analyze : Yojson.Basic.t -> Yojson.Basic.t
