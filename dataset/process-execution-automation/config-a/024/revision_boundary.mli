type termination =
  | Exited of int
  | Signaled of int
  | Stopped of int
  | Start_error of string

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

val find :
  revisions:(string * string) list -> program:string -> args:string list -> result
