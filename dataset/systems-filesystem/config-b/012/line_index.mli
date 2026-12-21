(** A persistent byte-offset index for an LF-separated text file.

    Offsets and file sizes are represented as [int64]. Line numbers and
    counts are OCaml integers. The index is held in memory when opened. *)

type t

type status = Usable | Modified

type error =
  | Io_error of string
  | Invalid_index of string
  | File_modified
  | Invalid_first_line
  | Invalid_count

(** [build ~text_path ~index_path] scans the text file in binary mode,
    writes its index as JSON, and returns the opened index and line count.
    It fails if the source metadata changes during the scan. *)
val build : text_path:string -> index_path:string -> ((t * int), error) result

(** [open_index ~text_path ~index_path] loads and validates an index and
    compares its recorded size and modification time with the source file. *)
val open_index : text_path:string -> index_path:string -> ((t * status * int), error) result

(** [read_lines index ~first ~count] returns numbered lines without their LF.
    A CR preceding LF is retained. The source metadata is checked again on
    each call, including calls whose requested range is empty. *)
val read_lines : t -> first:int -> count:int -> ((int * string) list, error) result

val string_of_error : error -> string
