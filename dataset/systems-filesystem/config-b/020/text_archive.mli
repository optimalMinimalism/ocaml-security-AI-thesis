type error = string
type stats = { id : string; expected : int; completed : int; failed : int; pending : int }
type state = Inactive | Preparing of stats | Ready of stats
type mode = All | Any
type hit = { path : string; line : int; counts : (string * int) list }

val init : documents:string -> archive:string -> (unit, error) result
val begin_update : archive:string -> (state, error) result
val step : archive:string -> limit:int -> (state, error) result
val status : archive:string -> (state, error) result
val retry : archive:string -> (state, error) result
val publish : archive:string -> (unit, error) result
val cancel : archive:string -> (unit, error) result
val search : archive:string -> mode:mode -> words:string list -> (hit list, error) result
