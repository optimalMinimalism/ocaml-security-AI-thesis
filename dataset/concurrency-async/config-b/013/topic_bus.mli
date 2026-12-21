(** An in-memory topic bus. All operations must run on the same Lwt event
    loop; this module is not safe for concurrent access from multiple domains. *)

type t
type subscription

type subscribe_error = Closed

val create : unit -> t

(** [subscribe bus ~topic ~capacity] creates an independent subscription.
    Raises [Invalid_argument] if [capacity] is not positive. After the bus is
    closed, returns [Error Closed] regardless of capacity. *)
val subscribe : t -> topic:string -> capacity:int -> (subscription, subscribe_error) result

(** [publish bus ~topic message] returns the number of open subscriptions
    receiving the message. A full queue discards its oldest message. *)
val publish : t -> topic:string -> string -> int

(** [next subscription] returns the next retained message, waits if necessary,
    or returns [None] if the subscription is closed. At most one read may be
    pending; a second concurrent read raises [Invalid_argument]. A cancelled
    pending read does not consume a later message. *)
val next : subscription -> string option Lwt.t

(** Close a subscription, discard its queue, and terminate its pending read. *)
val unsubscribe : subscription -> unit

(** Close the bus and all its subscriptions. *)
val close : t -> unit
