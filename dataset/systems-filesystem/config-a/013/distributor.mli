(** The source and destination paths of one planned or attempted move. *)
type move = { source : string; destination : string }

type status = Moved | Conflict | Error of string

type outcome = { move : move; status : status }

type execution = { outcomes : outcome list; next_index : int }

(** [preview ~input ~destinations ~start_index] lists regular files directly
    inside [input], sorted by name, and assigns them round-robin. It does not
    modify the filesystem. Destinations must be nonempty and [start_index]
    must be a valid zero-based index. *)
val preview : input:string -> destinations:string list -> start_index:int -> move list

(** [execute] attempts moves in sorted order. The destination index advances
    only when a move succeeds. Missing destination directories are created.
    Setup and input-directory errors are raised; individual move and directory
    creation errors are returned as outcomes. *)
val execute : input:string -> destinations:string list -> start_index:int -> execution
