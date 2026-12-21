type timestamp = {
  seconds : int64;
  fraction : int64;
  unix : float option;
}

type packet = {
  leap : int;
  version : int;
  mode : int;
  stratum : int;
  poll : int;
  precision : int;
  root_delay : float;
  root_dispersion : float;
  reference_identifier : string;
  reference_timestamp : timestamp;
  origin_timestamp : timestamp;
  receive_timestamp : timestamp;
  transmit_timestamp : timestamp;
  extra : string;
}

type error =
  | Incomplete_header of { length : int }
  | Non_finite_reference

let string_of_error = function
  | Incomplete_header { length } ->
      Printf.sprintf "Incomplete NTP header: %d bytes; at least 48 required" length
  | Non_finite_reference -> "Reference Unix time must be finite"

let byte s i = Char.code s.[i]

let signed_byte s i =
  let n = byte s i in
  if n >= 128 then n - 256 else n

let uint32 s i =
  let open Int64 in
  logor (shift_left (of_int (byte s i)) 24)
    (logor (shift_left (of_int (byte s (i + 1))) 16)
       (logor (shift_left (of_int (byte s (i + 2))) 8)
          (of_int (byte s (i + 3)))))

let era_length = 4294967296.0
let epoch_offset = 2208988800.0

let timestamp reference_unix s i =
  let seconds = uint32 s i in
  let fraction = uint32 s (i + 4) in
  let unix =
    if seconds = 0L && fraction = 0L then None
    else
      let base = Int64.to_float seconds -. epoch_offset
                 +. Int64.to_float fraction /. era_length in
      (* Reduce the reference first, avoiding overflow for finite references
         near the limits of the floating-point range. *)
      let remainder = mod_float reference_unix era_length in
      let delta = remainder -. base in
      let eras = floor (delta /. era_length) in
      let earlier_delta = base +. eras *. era_length -. remainder in
      let adjustment =
        if earlier_delta <= -. (era_length /. 2.0)
        then earlier_delta +. era_length
        else earlier_delta
      in
      (* Equality selects the earlier candidate, not the later one. *)
      let adjustment =
        if earlier_delta = -. (era_length /. 2.0)
        then earlier_delta else adjustment
      in
      Some (reference_unix +. adjustment)
  in
  { seconds; fraction; unix }

let parse ~reference_unix s =
  let length = String.length s in
  if length < 48 then Error (Incomplete_header { length })
  else if not (Float.is_finite reference_unix) then Error Non_finite_reference
  else
    let first = byte s 0 in
    let delay_raw = uint32 s 4 in
    let signed_delay =
      if Int64.compare delay_raw 0x80000000L >= 0
      then Int64.sub delay_raw 0x100000000L
      else delay_raw
    in
    Ok {
      leap = first lsr 6;
      version = (first lsr 3) land 7;
      mode = first land 7;
      stratum = byte s 1;
      poll = signed_byte s 2;
      precision = signed_byte s 3;
      root_delay = Int64.to_float signed_delay /. 65536.0;
      root_dispersion = Int64.to_float (uint32 s 8) /. 65536.0;
      reference_identifier = String.sub s 12 4;
      reference_timestamp = timestamp reference_unix s 16;
      origin_timestamp = timestamp reference_unix s 24;
      receive_timestamp = timestamp reference_unix s 32;
      transmit_timestamp = timestamp reference_unix s 40;
      extra = String.sub s 48 (length - 48);
    }
