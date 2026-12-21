type summary
exception Error of string * string * string
val empty_summary : unit -> summary
val record_created : summary -> string -> unit
val record_overwritten : summary -> string -> unit
val record_skipped : summary -> string -> unit
val record_directory : summary -> string -> unit
val summary_fields : summary -> (string * Yojson.Basic.t) list
val fail : operation:string -> path:string -> string -> 'a
val protect : operation:string -> path:string -> (unit -> 'a) -> 'a
val read_file : string -> string
val relative_path : operation:string -> string -> string
