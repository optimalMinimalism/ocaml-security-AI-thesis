type kind = Text of string | Binary

type file = {
  source : string;
  target : string;
  kind : kind;
}

type t = {
  directories : string list;
  files : file list;
}

val load : string -> t
val load_variables : string -> (string * string) list
