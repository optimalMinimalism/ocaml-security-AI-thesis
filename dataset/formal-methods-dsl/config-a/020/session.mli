type classification = Explicit of Solver.choice | Forced of bool * Solver.element list | Free
type provenance = Explicit_value of int | Derived of Solver.element list
type snapshot = { choices : Solver.choice list; classifications : (string * classification) list; proposal : Solver.assignment }
type export = Complete of (string * bool * provenance) list | Incomplete of string list
type command = Choose of string * bool | Remove of string | Undo | Inspect | Export
type rejection = Unknown_feature of string | No_choice of string | No_history | Incompatible of Solver.element list
type response = Updated of snapshot | Unchanged of snapshot | Inspected of snapshot | Exported of export | Rejected of rejection
type t
val create : string -> (t, [ `Diagnostics of Syntax.diagnostic list | `Incompatible of Solver.element list ]) result
val inspect : t -> snapshot
val apply : t -> command -> response
