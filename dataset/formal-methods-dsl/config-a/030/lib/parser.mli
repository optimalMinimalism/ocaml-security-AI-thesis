(** Parsing e validazione dei nomi. Le parole chiave sono riservate.
    Gli errori sintattici riportano il primo errore; quelli semantici
    vengono raccolti dopo un parsing riuscito. *)
val parse : string -> (Syntax.model, Syntax.diagnostic list) result
