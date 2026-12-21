(** Analyze a grammar and, if its predictive table is conflict-free, recognize a word.
    Grammar errors include a one-based line number. Word token indices are zero-based. *)
val run : grammar_text:string -> word_text:string -> (string, string) result
