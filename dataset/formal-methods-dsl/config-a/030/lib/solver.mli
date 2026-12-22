type t
type assignment = (string * bool) list
type choice = { id : int; feature : string; value : bool }
type evidence = Constraint of string | Choice of choice
type explanation = evidence list

(** Il modello deve essere stato validato da Parser.parse. *)
val create : Syntax.model -> t
val feature_names : t -> string list
val model_evidence : t -> explanation
val choice_evidence : choice list -> explanation
(** Enumerazione su tutto il dominio, anche se evidence omette vincoli. *)
val solutions : t -> explanation -> assignment list
(** Richiede evidence incompatibile. *)
val minimal_conflict : t -> explanation -> explanation
(** Richiede che evidence implichi il valore. *)
val explain : t -> explanation -> string -> bool -> explanation
val proposed : t -> assignment list -> assignment option
