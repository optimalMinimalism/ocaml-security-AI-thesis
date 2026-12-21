type start_line =
  | Request of { meth : string; uri : string }
  | Response of { status_code : int; reason : string }

type header = { name : string; value : string }

type message = {
  start_line : start_line;
  headers : header list;
  remainder : string;
}

type error = { line : int; description : string }

val parse : string -> (message, error) result
val find_all : message -> string -> string list
