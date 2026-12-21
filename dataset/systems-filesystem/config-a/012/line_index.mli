(** Persistent byte-offset index for LF-separated text files. *)

type t

type status = Usable | Modified

(** [build ~text_path ~index_path] constructs and saves an index, returning
    the index and its total number of lines. I/O and malformed-index errors
    are reported as exceptions. *)
val build : text_path:string -> index_path:string -> t * int

(** Open an existing index for [text_path], returning its status and line
    count. The index stores offsets and file metadata, not the text path. *)
val open_index : text_path:string -> index_path:string -> t * status * int

(** Read up to [count] lines starting at the one-based [first] line.
    The file metadata is checked again on every call. *)
val read_lines : t -> first:int -> count:int -> ((int * string) list, string) result
