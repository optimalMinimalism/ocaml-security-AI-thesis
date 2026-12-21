type update = { sensor : string; value : float }

(** [run ~quiet_period ~emit stream] emits the latest update for each sensor
    after a quiet interval, or immediately when [stream] closes. It resolves
    after all emissions have completed.

    [quiet_period] must be finite and strictly positive; otherwise [run]
    raises [Invalid_argument]. [emit] must complete without errors. *)
val run :
  quiet_period:float ->
  emit:(update -> unit Lwt.t) ->
  update Lwt_stream.t ->
  unit Lwt.t
