type scope = { id : string; parent : string option }
type declaration = { id : string; name : string; scope : string }
type reference = { id : string; name : string; scope : string }
type import = { source : string; source_name : string; alias : string }
type export =
  | Local of { declaration_id : string; public_name : string }
  | Reexport of { source : string; source_name : string; public_name : string }
type module_ = {
  name : string;
  scopes : scope list;
  declarations : declaration list;
  references : reference list;
  imports : import list;
  exports : export list;
}

type resolution = Missing | Resolved of string | Ambiguous of string list
type diagnostic =
  | Missing_import of { module_name : string; source : string; source_name : string; alias : string }
  | Missing_reexport of { module_name : string; source : string; source_name : string; public_name : string }
type reference_change = { reference_id : string; before : resolution option; after : resolution option }
type export_change = { module_name : string; public_name : string; before_ids : string list option; after_ids : string list option }
type update = Add of module_ | Replace of module_ | Remove of string
type update_result = {
  recalculated : string list;
  reference_changes : reference_change list;
  export_changes : export_change list;
}
type text_change = Declaration_text of string * string * string | Reference_text of string * string * string
type rename_preview = { text_changes : text_change list; reference_changes : reference_change list }
type t

val build : module_ list -> t
val resolve_reference : t -> string -> resolution option
val find_uses : t -> string -> string list
val exports : t -> string -> (string * string list) list option
val diagnostics : t -> diagnostic list
val update : t -> update -> t * update_result
val preview_rename : t -> string -> string -> rename_preview
