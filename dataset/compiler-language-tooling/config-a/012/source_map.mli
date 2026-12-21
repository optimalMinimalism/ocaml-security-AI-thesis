(** All offsets and columns count bytes. Lines and columns start at 1. *)

type document = { name : string; content : string }

type fragment = Literal of string | Copy of string * int * int

type source_position = {
  name : string;
  offset : int;
  line : int;
  column : int;
}

type error =
  | Duplicate_document of string
  | Document_not_found of string
  | Invalid_copy_range of { name : string; start_offset : int; end_offset : int; length : int }
  | Generated_offset_out_of_bounds of { offset : int; length : int }
  | Source_offset_out_of_bounds of { name : string; offset : int; length : int }
  | Unmapped of int

type t

(** Documents are checked for duplicate names in order, then fragments are
    checked in order. Copy ranges are half-open; empty ranges are allowed. *)
val build : document list -> fragment list -> (t, error) result
val generated_text : t -> string
val to_source : t -> int -> (source_position, error) result
val to_generated : t -> string -> int -> (int list, error) result
