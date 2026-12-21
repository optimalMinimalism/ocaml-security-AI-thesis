type request_method = Head | Other

type field = string * string

type event =
  | Headers of int * int * string * field list
  | Body of int * string
  | Trailers of int * field list
  | End_response of int
  | Error of int64 * string

type t

val create : request_method list -> t
val feed : t -> string -> event list
val finish : t -> event list
