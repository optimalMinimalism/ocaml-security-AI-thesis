type axis = Horizontal | Vertical

type panel = {
  id : string;
  title : string;
  open_ : bool;
  tabs : string list;
}

type layout =
  | Panel of panel
  | Split of axis * (int * layout) list

type path_element = Child of int | Field of string

type decode_error = {
  path : path_element list;
  message : string;
}

val encode : layout -> string
(** Encode as a version 2 document. Raises [Invalid_argument] if a split
    has fewer than two children or contains a non-positive weight. *)

val decode : string -> (layout, decode_error) result
(** Decode one complete version 1 or version 2 document. Child indices in
    error paths are zero-based. Syntax errors have an empty path. *)
