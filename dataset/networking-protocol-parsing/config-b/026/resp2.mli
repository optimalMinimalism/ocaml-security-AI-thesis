type value =
  | Simple of string
  | Error of string
  | Integer of int64
  | Bulk of string option
  | Array of value list option

type error = {
  position : int;
  description : string;
}

type t

val create : unit -> t
val feed : t -> string -> (value list, error) result
val finish : t -> (unit, error) result
