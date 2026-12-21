type summary = { part_count : int; total_bytes : int64 }

exception Error of string * string

val split : source:string -> output_dir:string -> max_bytes:int64 -> summary
val join : index_path:string -> output_path:string -> summary
