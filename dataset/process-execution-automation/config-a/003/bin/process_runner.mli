type exit_code =
  | Exited of int
  | Signaled of int
  | Stopped of int

type result = {
  command : Operation.command;
  stdout : string;
  stderr : string;
  exit_code : exit_code;
}

val run : Operation.command -> result
val exit_code_to_string : exit_code -> string
val succeeded : result -> bool
