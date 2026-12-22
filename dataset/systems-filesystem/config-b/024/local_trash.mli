type t

type entry = {
  id : int;
  original_path : string;
  name : string;
  removed_at : float;
}

type error =
  | Io_error of string
  | Invalid_catalog of string
  | Invalid_path of string
  | Not_regular_file of string
  | Conflict of string
  | Not_found of int
  | Id_exhausted

(** Opens or creates a trash directory. No concurrent access is supported,
    including through multiple handles. Reopening invalidates earlier handles.
    The trash and managed files must be on the same filesystem. *)
val open_trash : string -> (t, error) result

(** Moves a regular file, but not a symbolic link, into the trash.
    Files inside the trash directory are rejected. *)
val remove : t -> string -> (int, error) result

(** Returns catalog entries ordered by ascending identifier. *)
val list : t -> entry list

(** Restores to the original path, or to [destination]. Missing parent
    directories are created. Existing destinations, including dangling
    symbolic links, are never overwritten. Returns the absolute destination. *)
val restore : t -> ?destination:string -> int -> (string, error) result

(** Permanently deletes an entry. *)
val purge : t -> int -> (unit, error) result

val string_of_error : error -> string
