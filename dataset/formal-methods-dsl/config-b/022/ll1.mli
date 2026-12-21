(** Analizza la grammatica e, se LL(1), riconosce la parola.
    Gli indici dei token partono da zero.
    [Ok] contiene il rapporto, anche quando sono presenti conflitti.
    [Error] contiene un errore grammaticale oppure il rapporto completo
    con traccia e rifiuto della parola. *)
val run : grammar_text:string -> word_text:string -> (string, string) result
