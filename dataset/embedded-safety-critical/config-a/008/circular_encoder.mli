(** The scale is expressed in physical units per count; the window is in
    microseconds. The modulus must be at least two, the scale finite and
    positive, and the window strictly positive. *)
type config = {
  modulus : int;
  scale : float;
  window_us : int64;
}

type error =
  | Invalid_config
  | Raw_out_of_range
  | Non_increasing_timestamp
  | No_sample

type t

type measurement = {
  displacement : int64;
  position : int64;
  physical_position : float;
  velocity : float option;
}

val create : config -> (t, error) result

(** On error, the state is unchanged. The first sample has zero displacement
    and position. Subsequent timestamps must be strictly increasing. *)
val sample : t -> timestamp_us:int64 -> raw:int -> (measurement, error) result

(** Set the position at the last sample, preserving its raw value and restarting
    the velocity window. On error, the state is unchanged. *)
val zero : t -> position:int64 -> (unit, error) result
