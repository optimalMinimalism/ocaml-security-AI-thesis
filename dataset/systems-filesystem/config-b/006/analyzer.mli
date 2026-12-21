type directory = { path : string; file_count : int64; total_bytes : int64 }
type file = { path : string; size_bytes : int64 }
type error = { path : string; message : string }
type report = { directories : directory list; largest_files : file list; errors : error list }

val analyze : root:string -> k:int -> excluded_names:string list -> report
val to_json : report -> Yojson.Safe.t
