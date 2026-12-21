(** Binary exchange format for ordered musical events. *)

type event_data =
  | Note_on of { channel : int; note : int; velocity : int }
  | Note_off of { channel : int; note : int }
  | Tempo of { microseconds_per_quarter : int64 }

type event = { time : int64; data : event_data }
type sequence = { ticks_per_quarter : int; events : event list }

(** For decoding, [position] is an absolute byte offset in the input. For
    encoding, it is the byte offset where the invalid field would be written.
    An invalid decode offset is reported at the supplied offset. *)
type error =
  | Unrepresentable_sequence of { position : int; reason : string }
  | Incomplete_data of { position : int; reason : string }
  | Unrecognized_structure of { position : int; reason : string }

val encode : sequence -> (bytes, error) result
val decode : bytes -> offset:int -> (sequence * int, error) result
