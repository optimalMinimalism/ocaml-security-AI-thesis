(** Controlla una derivazione esplicita, senza cercare dimostrazioni.
    Il successo contiene [conclusion] (stringa) e [used_globals]
    (array di identificatori distinti, ordinati con [String.compare]).
    Gli errori iniziano con il percorso JSON interessato. *)
val check : Yojson.Basic.t -> (Yojson.Basic.t, string) result
