type entry = {
  id : int;
  original_path : string;
  name : string;
  removed_at : string;
}

type error =
  | Not_found of int
  | Conflict of string
  | Invalid_argument of string
  | Storage_error of string

type t

val open_trash : string -> (t, error) result
val remove : t -> string -> (int, error) result
val list : t -> (entry list, error) result
val restore : t -> ?destination:string -> int -> (string, error) result
val purge : t -> int -> (unit, error) result
val string_of_error : error -> string
