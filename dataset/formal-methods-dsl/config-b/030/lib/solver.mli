type t
type assignment

type choice = { id : int; name : string; value : bool }
(** Gli identificatori sono distinti per costruzione: Constraint e Choice
    appartengono a spazi separati. Choice conserva anche il valore verificabile. *)
type item = Constraint of string | Choice of choice

val create : Syntax.model -> (t, Syntax.diagnostic list) result
val feature_names : t -> string list
val has_feature : t -> string -> bool
val constraint_items : t -> item list

(** Tutte le assegnazioni del dominio, incluse quelle che violano vincoli
    non elencati, vengono considerate. Ordine lessicografico false < true. *)
val models : t -> item list -> assignment list
val value : t -> assignment -> string -> bool
val bindings : t -> assignment -> (string * bool) list

(** Sottoinsieme minimale per inclusione che, con l'eventuale assunzione
    aggiuntiva fissa, e' incompatibile. Invalid_argument se compatibile.
    Nomi ed etichette passati a queste funzioni devono appartenere al modello. *)
val minimal_unsat :
  t -> item list -> opposite:(string * bool) option -> item list

(** Massimizza i default; a parita' sceglie il vettore lessicograficamente
    minimo. La lista non puo' essere vuota. *)
val best : t -> assignment list -> assignment
