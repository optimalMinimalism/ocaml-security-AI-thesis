(** All offsets and lengths refer to bytes in the original input. *)
type parse_error = { offset : int; description : string }

type parameter = { name : string; value : string }

type structured_element = {
  id : string;
  parameters : parameter list;
}

type msg = {
  text : string;
  has_utf8_bom : bool;
}

type message = {
  priority : int;
  facility : int;
  severity : int;
  version : int;
  timestamp : string option;
  hostname : string option;
  app_name : string option;
  procid : string option;
  msgid : string option;
  structured_data : structured_element list;
  msg : msg option;
}

(** Parse exactly one RFC 5424 message, with VERSION = 1.
    Repeated SD identifiers and parameter names are retained in order.
    Unknown parameter escape sequences retain their backslash.
    MSG without a UTF-8 BOM is retained as arbitrary bytes; MSG with a
    BOM and all structured parameter values must contain valid UTF-8. *)
val parse : string -> (message, parse_error) result
