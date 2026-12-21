(** Analizza un solo termine e ne restituisce il tipo canonico.
    Gli errori contengono riga e colonna, entrambe a partire da 1. *)
val check_string : string -> (string, string) result
