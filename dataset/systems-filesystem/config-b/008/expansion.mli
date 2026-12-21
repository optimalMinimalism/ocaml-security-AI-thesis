type file = { source : string; target : string; kind : Model.kind; contents : string }
type t = { directories : string list; files : file list }
exception Missing of string list
val expand : (string * string) list -> Model.t -> t
