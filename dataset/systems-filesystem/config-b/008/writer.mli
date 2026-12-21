type policy = Skip | Overwrite
type summary = { mutable created : string list; mutable overwritten : string list; mutable skipped : string list; mutable directories_created : string list }
exception Error of string * string * summary
val empty : unit -> summary
val json : summary -> Yojson.Basic.t
val run : string -> policy -> Expansion.t -> summary
