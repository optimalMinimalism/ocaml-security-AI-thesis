type axis = Horizontal | Vertical

type layout =
  | Panel of {
      id : string;
      title : string;
      is_open : bool;
      tabs : string list;
    }
  | Split of {
      axis : axis;
      children : (int * layout) list;
    }

type path_step =
  | Child of int
  | Field of string

(** Child indices are zero-based. The empty path denotes the root node
    or a document/syntax error. Field "version" denotes document metadata.
    For a child weight, the path ends in [Child i; Field "weight"]. *)
type decode_error = {
  path : path_step list;
  description : string;
}

(** Always produces a version-2 document. Strings are escaped by sexplib.
    @raise Invalid_argument if a split has fewer than two children or a
    weight is nonpositive. *)
val encode : layout -> string

(** Reads exactly one S-expression. Accepts versions 1 and 2; an omitted
    [open] field defaults to true only in version 1. Unknown or repeated
    fields are rejected, including document fields. *)
val decode : string -> (layout, decode_error) result

val string_of_path : path_step list -> string
val string_of_decode_error : decode_error -> string
