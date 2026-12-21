exception Failure of string * string option * string
val fail : ?path:string -> string -> string -> 'a
val protect : string -> string -> (unit -> 'a) -> 'a
val read_file : string -> string
val relative_target : string -> string
