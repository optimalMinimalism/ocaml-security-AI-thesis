type payload = Text of string | Binary of string

type file = {
  target : string;
  payload : payload;
}

type plan = {
  directories : string list;
  files : file list;
}

exception Missing_variables of string list

val expand : (string * string) list -> Loader.template -> plan
