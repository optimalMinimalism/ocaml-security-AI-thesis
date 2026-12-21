type kind = Text | Binary
type file = { source : string; target : string; kind : kind; contents : string }
type t = { directories : string list; files : file list }
exception Error of string * string
val load : string -> t
val variables : string -> (string * string) list
