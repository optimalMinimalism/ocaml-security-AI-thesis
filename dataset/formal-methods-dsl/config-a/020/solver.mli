type choice = { id : int; feature : string; value : bool }
type element = Constraint of string | Choice of choice
type assignment = (string * bool) list
val assignments : Syntax.model -> element list -> assignment list
val minimal_unsat : Syntax.model -> element list -> element list
val explanation : Syntax.model -> element list -> string -> bool -> element list
val model_elements : Syntax.model -> element list
