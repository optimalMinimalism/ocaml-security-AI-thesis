type t
type subscription

type subscribe_error = Closed

val create : unit -> t
(** [subscribe bus ~topic ~capacity] requires [capacity > 0]; otherwise it
    raises [Invalid_argument]. A closed bus returns [Error Closed]. *)
val subscribe : t -> topic:string -> capacity:int -> (subscription, subscribe_error) result
val publish : t -> topic:string -> string -> int
(** [next sub] waits for a message, or returns [None] when closed. At most one
    call may be pending per subscription; a concurrent call raises
    [Invalid_argument]. A cancelled pending read releases that slot. *)
val next : subscription -> string option Lwt.t
val unsubscribe : subscription -> unit
val close : t -> unit
