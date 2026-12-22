(** OCaml 5.x; only the standard library is required.
    All lists returned by this interface are sorted using structural comparison,
    or by their identifying string fields. Candidate and use lists are unique.
    Module names and declaration/reference identifiers must be globally unique;
    scope identifiers need only be unique within their module. Inputs are
    assumed coherent. Updates are immutable and can also change diagnostics
    without changing reference or export states. *)
type scope = { scope_id : string; parent : string option }
type declaration = { declaration_id : string; name : string; scope : string }
type reference = { reference_id : string; name : string; scope : string }
type import = { source : string; exported : string; alias : string }
type export =
  | Local of { declaration_id : string; public_name : string }
  | Reexport of { source : string; source_name : string; public_name : string }
type module_tree = {
  module_name : string;
  scopes : scope list;
  declarations : declaration list;
  references : reference list;
  imports : import list;
  exports : export list;
}
type resolution = Missing | Resolved of string | Ambiguous of string list
type diagnostic =
  | Reference_issue of {
      module_name : string; reference_id : string; state : resolution
    }
  | Empty_import of {
      module_name : string; source : string; exported : string; alias : string
    }
  | Empty_reexport of {
      module_name : string; source : string; source_name : string;
      public_name : string
    }
type reference_change = {
  reference_id : string;
  before : resolution option;
  after : resolution option;
}
type export_change = {
  module_name : string;
  public_name : string;
  before_candidates : string list option;
  after_candidates : string list option;
}
type changes = {
  reference_changes : reference_change list;
  export_changes : export_change list;
}
type update = Add of module_tree | Replace of module_tree | Remove of string
type t
type update_result = {
  index : t;
  recalculated_modules : string list;
  changes : changes;
}
type edit_target = Declaration of string | Reference of string
type text_edit = {
  module_name : string;
  target : edit_target;
  old_name : string;
  new_name : string;
}
type rename_preview = {
  edits : text_edit list;
  changes : changes;
  diagnostics : diagnostic list;
}
val build : module_tree list -> t
val resolve_reference : t -> string -> resolution option
val find_uses : t -> string -> string list
(** Export tables include explicitly declared public names even when empty. *)
val export_table : t -> string -> (string * string list) list option
val diagnostics : t -> diagnostic list
(** Add requires an absent module; Replace and Remove require a present module.
    Invalid operations raise Invalid_argument. The recalculated list includes
    a removed module, whose cached results were discarded. *)
val update : t -> update -> update_result
(** Unknown declaration identifiers raise Invalid_argument. Public export names
    and import aliases remain unchanged. The current index is never mutated. *)
val preview_rename : t -> string -> string -> rename_preview
