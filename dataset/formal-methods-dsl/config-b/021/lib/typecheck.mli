(** Analizza un solo termine e restituisce il suo tipo canonico oppure
    un messaggio di errore con riga e colonna, entrambe a partire da 1. *)
val check_string : string -> (string, string) result
