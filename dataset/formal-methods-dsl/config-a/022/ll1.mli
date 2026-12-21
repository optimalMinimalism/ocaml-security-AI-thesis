(** Analizza la grammatica e, se LL(1), riconosce la parola.
    Gli indici dei token partono da zero; l'indice EOF è la lunghezza.
    I conflitti sono un risultato Ok e impediscono il riconoscimento.
    Error indica una grammatica non valida o una parola rifiutata. *)
val run : grammar_text:string -> word_text:string -> (string, string) result
