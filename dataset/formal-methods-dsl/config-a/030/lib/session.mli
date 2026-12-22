type t
type command = Choose of string * bool | Remove of string | Undo | Inspect | Export
type classification =
  | Explicit of Solver.choice
  | Forced of bool * Solver.explanation
  | Free
type snapshot = {
  choices : Solver.choice list;
  classifications : (string * classification) list;
  proposal : Solver.assignment;
  compatible_count : int;
}
type provenance = Explicit_value of int | Derived of Solver.explanation
type exported_value = { feature : string; value : bool; provenance : provenance }
type command_error =
  | Unknown_feature of string
  | No_explicit_choice of string
  | No_history
  | Incompatible of { candidate : Solver.choice; core : Solver.explanation }
type response =
  | Updated of snapshot
  | Unchanged of snapshot
  | Inspected of snapshot
  | Exported of exported_value list
  | Incomplete of string list
  | Rejected of command_error
type creation_error =
  | Diagnostics of Syntax.diagnostic list
  | Inconsistent_model of Solver.explanation

val create : string -> (t, creation_error) result
val inspect : t -> snapshot
(** Stato persistente: in caso di rifiuto viene restituita la stessa sessione.
    Gli identificatori sono progressivi nella linea di sessione restituita,
    anche attraverso Undo e tentativi respinti. *)
val apply : t -> command -> t * response
