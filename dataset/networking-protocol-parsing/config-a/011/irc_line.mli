type command = Named of string | Numeric of int

type tag = string * string option

type message = {
  tags : tag list;
  prefix : string option;
  command : command;
  params : string list;
}

type error = {
  position : int;
  description : string;
}

(** Parse one IRC line. Positions are zero-based byte offsets into the input.
    A final CRLF is optional. *)
val parse : string -> (message, error) result
