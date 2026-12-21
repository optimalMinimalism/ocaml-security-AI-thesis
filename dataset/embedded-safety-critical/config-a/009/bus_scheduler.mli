(** All times are in microseconds. The only required library is the OCaml
    standard library. *)

type request = {
  id : string;
  priority : int;
  release : int64;
  duration : int64;
  deadline : int64;
}

type command =
  | Submit of int64 * request
  | Cancel of int64 * string
  | Advance of int64

type event =
  | Started of string * int64
  | Completed of string * int64
  | Expired of string * int64
  | Cancelled of string * int64

type error =
  | Invalid_request of string
  | Reused_id of string
  | Regressive_time of int64

type bus = Free | Busy of request

type view = {
  now : int64;
  bus : bus;
  waiting : request list;
}

type outcome = {
  events : event list;
  cancelled : bool option;
}

type t

val create : unit -> t
(** [step state command] processes autonomous events through the command time,
    then applies the command. On error, the state is unchanged. For [Cancel],
    [cancelled] is [Some true] exactly when a waiting request was removed;
    for other commands it is [None]. *)
val step : t -> command -> (outcome, error) result
val snapshot : t -> view
