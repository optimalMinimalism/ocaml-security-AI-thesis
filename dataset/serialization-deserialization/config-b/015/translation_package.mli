(** Requires OCaml 5.x and Yojson.Basic. *)

type phase = Reading | Finalization | Resolution

type error = {
  phase : phase;
  message : string;
  language : string option;
  key : string option;
}

type t

val create : unit -> t
val begin_import : t -> string -> (unit, error) result
val load_catalog : t -> language:string -> string -> (unit, error) result
val finalize : t -> (unit, error) result
val resolve : t -> language:string -> key:string -> count:int option ->
  params:(string * string) list -> (string, error) result
val export : t -> ((string * (string * string) list), error) result
