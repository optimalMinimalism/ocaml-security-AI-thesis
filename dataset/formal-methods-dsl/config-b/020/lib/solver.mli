type choice = { id : int; feature : string; value : bool }
type item = Constraint of string | Choice of choice
type assignment = (string * bool) list
val assignments : Syntax.model -> assignment list
val compatible : Syntax.model -> item list -> assignment -> bool
val all_items : Syntax.model -> choice list -> item list
val satisfying : Syntax.model -> item list -> assignment list
val minimal_unsat : Syntax.model -> item list -> (string * bool) option -> item list
