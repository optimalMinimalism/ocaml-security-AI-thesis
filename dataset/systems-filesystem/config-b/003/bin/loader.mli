type payload = Text of string | Binary of string

type file = {
  target : string;
  payload : payload;
}

type template = {
  directories : string list;
  files : file list;
}

val load : string -> template
val variables : string -> (string * string) list
