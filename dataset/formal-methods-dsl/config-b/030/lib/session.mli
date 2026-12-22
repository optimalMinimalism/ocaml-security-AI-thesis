type t

type provenance =
  | Explicit of int
  | Derived of Solver.item list

type classification =
  | Fixed of bool * provenance
  | Free

type view = {
  choices : Solver.choice list;
  classifications : (string * classification) list;
  proposal : (string * bool) list;
  compatible_count : int;
}

type exported_value = {
  name : string;
  value : bool;
  provenance : provenance;
}

type creation_error =
  | Diagnostics of Syntax.diagnostic list
  | Inconsistent of Solver.item list

type command =
  | Choose of string * bool
  | Remove of string
  | Undo
  | Inspect
  | Export

type command_error =
  | Unknown_feature of string
  | No_explicit_choice of string
  | Empty_history
  | Incompatible of { candidate : Solver.choice; core : Solver.item list }
  | Unresolved of string list

type response =
  | Updated of view
  | Unchanged of view
  | Undone of view
  | Inspected of view
  | Exported of exported_value list
  | Rejected of command_error

val create : string -> (t, creation_error) result
val inspect : t -> view
val apply : t -> command -> response
