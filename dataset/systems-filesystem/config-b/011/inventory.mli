(** Metadata for a regular file. [path] is relative to the scanned directory. *)
type entry = {
  path : string;
  size : int64;
  mtime : float;
}

(** Snapshots returned by [scan] and [load] are sorted by path. *)
type snapshot = entry list

(** Paths in each class are sorted. [size_delta] is final minus initial bytes. *)
type comparison = {
  added : string list;
  removed : string list;
  modified : string list;
  unchanged : string list;
  added_count : int;
  removed_count : int;
  modified_count : int;
  unchanged_count : int;
  size_delta : int64;
}

(** Recursively inventory regular files, ignoring symbolic links and special files.
    The root must itself be a directory, not a symbolic link. Filesystem errors
    are propagated. *)
val scan : string -> snapshot

(** Save a snapshot as JSON, sorted by path. *)
val save : string -> snapshot -> unit

(** Load a snapshot, validating its entries and sorting them by path.
    Invalid data raises [Invalid_argument]. *)
val load : string -> snapshot

(** Compare initial and final snapshots. Duplicate paths are rejected. *)
val compare : snapshot -> snapshot -> comparison
