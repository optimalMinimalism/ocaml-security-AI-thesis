type message_type = Text | Binary

type event =
  | Message of message_type * string
  | Ping of string
  | Pong of string
  | Close of (int * string) option

type error = { offset : int; reason : string }

type state = Open | Closed | Finished | Error of error

type outcome = { events : event list; error : error option }

type t

val create : unit -> t
val feed : t -> string -> outcome
val finish : t -> outcome
val reset : t -> unit
val state : t -> state
