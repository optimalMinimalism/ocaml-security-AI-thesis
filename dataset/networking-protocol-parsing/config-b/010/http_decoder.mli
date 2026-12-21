(** Incremental HTTP/1.1 response decoder. Only the OCaml standard library
    is required. Offsets are zero-based byte positions in the connection. *)

type request_method = Head | Other

type event =
  | Headers of int * int * string * (string * string) list
  | Body of int * string
  | Trailers of int * (string * string) list
  | End_response of int
  | Error of int64 * string

type t

(** [create methods] raises [Invalid_argument] if [methods] is empty. *)
val create : request_method list -> t

(** Feed arbitrary bytes. Body event boundaries can depend on fragmentation. *)
val feed : t -> string -> event list

(** Signal EOF. Subsequent calls to either function return [[]]. *)
val finish : t -> event list
