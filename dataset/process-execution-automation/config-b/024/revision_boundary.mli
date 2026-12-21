type termination =
  | Exited of int
  | Signaled of int
  | Stopped of int
  | Launch_failed of string

type check = {
  revision : string;
  directory : string;
  termination : termination;
  stdout : string;
  stderr : string;
}

type outcome =
  | Boundary of { last_zero : string; first_one : string }
  | Inconclusive of string

type result = { outcome : outcome; checks : check list }

(** [find] assumes that successful exit codes are monotone from 0 to 1.
    [program] must be an absolute path. Each revision is checked at most once.
    The checks are returned in execution order. *)
val find :
  revisions:(string * string) list -> program:string -> args:string list -> result
