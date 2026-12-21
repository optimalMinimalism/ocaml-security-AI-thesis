type policy = Skip | Overwrite

type summary
val empty_summary : unit -> summary
val summary_json : summary -> Yojson.Safe.t
val write : destination:string -> policy:policy -> summary:summary -> Expansion.t -> unit
