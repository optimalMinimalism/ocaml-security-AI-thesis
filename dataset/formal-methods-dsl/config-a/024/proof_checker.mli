(** Controlla una derivazione esplicita, senza cercare dimostrazioni.
    Gli errori iniziano con il percorso JSON interessato. *)
val check : Yojson.Basic.t -> (Yojson.Basic.t, string) result
