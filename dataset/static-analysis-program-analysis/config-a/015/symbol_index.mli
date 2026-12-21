type scope = { scope_id : string; parent : string option }
type declaration = { declaration_id : string; name : string; scope : string }
type reference = { reference_id : string; name : string; scope : string }
type import = { source : string; exported_name : string; alias : string }
type export = Local of string * string | Reexport of string * string * string
type modul = { module_name : string; scopes : scope list; declarations : declaration list; references : reference list; imports : import list; exports : export list }
type resolution = Missing | Resolved of string | Ambiguous of string list
type diagnostic = Import_missing of string * import | Reexport_missing of string * export
type reference_change = { reference_id : string; before : resolution option; after : resolution option }
type export_change = { module_name : string; public_name : string; before_ids : string list; after_ids : string list }
type update_result = { recalculated : string list; reference_changes : reference_change list; export_changes : export_change list }
type update = Add of modul | Replace of modul | Remove of string
type text_change = Declaration_text of string * string * string | Reference_text of string * string * string
type rename_preview = { text_changes : text_change list; resolution_changes : reference_change list }
type t
val build : modul list -> t
val resolve_reference : t -> string -> resolution option
val find_uses : t -> string -> string list
val exports : t -> string -> (string * string list) list
val diagnostics : t -> diagnostic list
val update : t -> update -> t * update_result
val preview_rename : t -> string -> string -> rename_preview option
