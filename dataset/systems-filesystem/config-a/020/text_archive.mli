type error = string
type phase = Idle | Preparing | Ready
type statistics = { id : string option; phase : phase; expected : int; completed : int; errors : (string * string) list; pending : int }
type result = { path : string; line : int; counts : (string * int) list }
type mode = All | Any
val init : documents:string -> archive:string -> (unit, error) Stdlib.result
val begin_update : archive:string -> (statistics, error) Stdlib.result
val step : archive:string -> limit:int -> (statistics, error) Stdlib.result
val status : archive:string -> (statistics, error) Stdlib.result
val retry : archive:string -> (statistics, error) Stdlib.result
val publish : archive:string -> (unit, error) Stdlib.result
val cancel : archive:string -> (unit, error) Stdlib.result
val search : archive:string -> mode:mode -> words:string list -> (result list, error) Stdlib.result
