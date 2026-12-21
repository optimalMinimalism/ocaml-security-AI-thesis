type parameter = { name : string; value : string }
type structured_element = { id : string; params : parameter list }
type msg = { text : string; has_utf8_bom : bool }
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
type parse_error = { offset : int; description : string }
val parse : string -> (message, parse_error) result
