type transition = { source : string; operation : string; target : string }
type protocol = { name : string; states : string list; initial : string; transitions : transition list }
type node_kind =
  | New of string * string * string
  | Copy of string * string * string
  | Apply of string * string * string
  | Branch of string list
  | Call of string * string * string list * string
  | Return of string
type node = { id : string; kind : node_kind }
type procedure = { name : string; params : string list; locals : string list; entry : string; nodes : node list }
type program = { protocols : protocol list; procedures : procedure list; entry : string; max_depth : int }
type report = Yojson.Basic.t
val program_of_json : Yojson.Basic.t -> program
val analyze : program -> report
