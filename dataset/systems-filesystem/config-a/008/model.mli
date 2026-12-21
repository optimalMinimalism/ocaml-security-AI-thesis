type kind = Text | Binary
type file = { source : string; target : string; kind : kind }
type t = { directories : string list; files : file list }
val load : string -> t
val variables : string -> (string * string) list
val read_file : string -> string
