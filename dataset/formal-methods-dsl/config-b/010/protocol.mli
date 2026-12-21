type error = { offset : int option; kind : string; detail : string }
type model
type goal = { states : (string * string) list; empty_channels : string list }
type configuration = { id : int; states : (string * string) list; queues : (string * string list) list; completion : bool; deadlock : bool; matches_goal : bool }
type step = { process : string; transition : int }
type edge = { source : int; target : int; step : step }
type path = { configurations : int list; steps : step list }
type search_result = Found of path | Absent | Unknown
type exploration_status = Complete | Interrupted
type report = { configurations : configuration list; edges : edge list; status : exploration_status; completion : search_result; deadlock : search_result; goal : search_result }
val parse : string -> (model, error) result
val explore : model -> goal:goal -> max_configurations:int -> (report, error) result
