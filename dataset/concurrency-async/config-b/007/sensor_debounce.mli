type update = { sensor : string; value : float }

(** [run ~quiet_period ~emit stream] emits the latest update for each sensor
    after its quiet period. When the stream closes, pending updates are emitted
    immediately, and the promise resolves after all callbacks finish.

    [quiet_period] must be finite and strictly positive. *)
val run :
  quiet_period:float ->
  emit:(update -> unit Lwt.t) ->
  update Lwt_stream.t ->
  unit Lwt.t
