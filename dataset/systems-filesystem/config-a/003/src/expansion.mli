type content = Text of string | Binary of string

type file = { target : string; content : content }
type t = { directories : string list; files : file list }

exception Missing_variables of string list

val expand : (string * string) list -> Model.t -> t
