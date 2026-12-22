(** Immutable symbol index. All public result lists are deterministically sorted.
    Identifiers are compared lexicographically. No external libraries are used. *)
type declaration_id = string
type reference_id = string
type scope_id = string

type scope = { scope_id : scope_id; parent : scope_id option }
type declaration = {
  declaration_id : declaration_id;
  name : string;
  scope : scope_id;
}
type reference = {
  reference_id : reference_id;
  name : string;
  scope : scope_id;
}
type import = { source_module : string; source_name : string; alias : string }
type export =
  | Local of { declaration_id : declaration_id; public_name : string }
  | Reexport of {
      source_module : string;
      source_name : string;
      public_name : string;
    }
type module_tree = {
  module_name : string;
  scopes : scope list;
  declarations : declaration list;
  references : reference list;
  imports : import list;
  exports : export list;
}

type resolution = Resolved of declaration_id | Missing | Ambiguous of declaration_id list

type diagnostic_site =
  | Import_site of int
  | Reexport_site of int
  | Reference_site of reference_id

type diagnostic_reason =
  | Missing_module of string
  | Empty_export of string * string
  | Unresolved_reference
  | Ambiguous_reference of declaration_id list

type diagnostic = {
  module_name : string;
  site : diagnostic_site;
  reason : diagnostic_reason;
}

type reference_change = {
  reference_id : reference_id;
  before : resolution option;
  after : resolution option;
}
type export_change = {
  module_name : string;
  public_name : string;
  before : declaration_id list option;
  after : declaration_id list option;
}
type changes = {
  reference_changes : reference_change list;
  export_changes : export_change list;
}

type update = Add of module_tree | Replace of module_tree | Remove of string

type t

type update_result = {
  index : t;
  recomputed_modules : string list;
  changes : changes;
}

type edit_target = Declaration of declaration_id | Reference of reference_id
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
(** Duplicate module names raise [Invalid_argument]. Input trees and global
    declaration/reference identifiers must otherwise be coherent. *)

val resolve_reference : t -> reference_id -> resolution option
(** [None] means that the reference identifier is not in the project. *)

val find_uses : t -> declaration_id -> reference_id list
(** Only uniquely resolved references are included. *)

val export_table : t -> string -> (string * declaration_id list) list option
(** Explicitly exported names with no candidates are retained as empty entries.
    [None] means that the module does not exist. *)

val diagnostics : t -> diagnostic list

val update : t -> update -> update_result
(** Add requires an absent module; Replace and Remove require an existing one.
    Violations raise [Invalid_argument]. Dependencies from both versions are
    used, including dependencies on absent modules. Removed modules appear in
    [recomputed_modules], although their caches are deleted rather than built. *)

val preview_rename : t -> declaration_id -> string -> rename_preview
(** Raises [Invalid_argument] for an unknown declaration. Only the declaration
    and its currently uniquely resolved uses receive textual edits. Explicit
    export names and import aliases never change. The original index is intact. *)
