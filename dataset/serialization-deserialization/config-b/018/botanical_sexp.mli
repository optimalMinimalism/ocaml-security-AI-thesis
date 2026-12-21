(** A period may cross the end of the year when [start_month > end_month]. *)
type flowering = {
  start_month : int;
  end_month : int;
}

type node =
  | Group of group
  | Species of species

and group = {
  name : string;
  children : node list;
}

and species = {
  scientific : string;
  common : string list;
  flowering : flowering option;
}

(** Path components identify fields and zero-based list indices. An empty
    path identifies the root or a text parsing error. *)
type error = {
  path : string list;
  message : string;
}

(** Parse exactly one S-expression and decode it. *)
val of_string : string -> (node, error) result

(** Encode as an indented S-expression. Raises [Invalid_argument] if a
    flowering month is outside 1 through 12. *)
val to_string : node -> string
