type summary = { part_count : int; total_bytes : int64 }

exception Error of string * string
(** [Error (path, message)] identifies the affected path. Written files are
    retained on failure. Existing output paths are never overwritten. *)

val split : source:string -> output_dir:string -> max_bytes:int64 -> summary
(** Split a regular file into consecutive binary parts and write index.json.
    An empty source produces no parts. Sizes are signed 64-bit integers. *)

val join : index_path:string -> output:string -> summary
(** Validate the index, its declared total, and every listed regular part's
    size before creating output. Other directory entries are ignored.
    Inputs must remain unchanged during execution. *)

val summary_to_json : summary -> Yojson.Safe.t
