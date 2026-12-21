type t
type command = Choose of string * bool | Remove of string | Undo | Inspect | Export
type classification = Explicit of Solver.choice | Forced of bool * Solver.item list | Free
type view = { choices : Solver.choice list; classifications : (string * classification) list; proposal : Solver.assignment }
type provenance = Explicit_value of int | Derived of Solver.item list
type exported = (string * bool * provenance) list
type error = Unknown_feature of string | Not_chosen of string | No_history | Incompatible of Solver.item list
type response = Updated of view | Unchanged of view | Inspected of view | Exported of exported | Still_free of string list | Rejected of error
type creation_error = Diagnostics of Syntax.diagnostic list | Inconsistent_model of Solver.item list
val create : string -> (t, creation_error) result
val inspect : t -> view
val apply : t -> command -> response
