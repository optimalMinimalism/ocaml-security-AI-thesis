(** Incremental decoder for one direction of a WebSocket byte stream.
    Only the OCaml standard library is required. Text and close reasons are
    returned as bytes; UTF-8 and close-code validity are not checked.

    Offsets identify the first byte of the offending frame, except that a
    truncated stream is reported at the total number of bytes received.
    After [Closed] or [Finished], input is ignored. After [Error e], input
    is ignored and subsequent outcomes retain [e]. *)

type message_type = Text | Binary

type event =
  | Message of message_type * string
  | Ping of string
  | Pong of string
  | Close of (int * string) option

type error = { offset : int; message : string }

type state = Open | Closed | Finished | Error of error

type outcome = { events : event list; error : error option }

type t

val create : unit -> t
val feed : t -> string -> outcome
val finish : t -> outcome
val reset : t -> unit
val state : t -> state
