(** Lexer e parser inclusi. Restituisce il primo errore lessicale/sintattico.
    I controlli semantici sono eseguiti da Solver.create. *)
val parse : string -> (Syntax.model, Syntax.diagnostic list) result
