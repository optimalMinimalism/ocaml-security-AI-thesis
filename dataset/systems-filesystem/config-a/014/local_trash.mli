type t

type entry = {
  id : int;
  original_path : string;
  name : string;
  removed_at : float;
}

type error =
  | Not_found of int
  | Conflict of string
  | Invalid_input of string
  | Io_error of string
  | Catalog_error of string

val open_trash : string -> (t, error) result
val remove : t -> string -> (int, error) result
val list : t -> (entry list, error) result
val restore : t -> ?destination:string -> int -> (string, error) result
val purge : t -> int -> (unit, error) result
