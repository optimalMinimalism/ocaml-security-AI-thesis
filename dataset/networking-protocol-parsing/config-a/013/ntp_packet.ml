type timestamp = {
  seconds : int64;
  fraction : int64;
}

type packet = {
  leap_indicator : int;
  version : int;
  mode : int;
  stratum : int;
  poll : int;
  precision : int;
  root_delay : float;
  root_dispersion : float;
  reference_identifier : string;
  reference_timestamp : timestamp;
  originate_timestamp : timestamp;
  receive_timestamp : timestamp;
  transmit_timestamp : timestamp;
  reference_unix : float option;
  originate_unix : float option;
  receive_unix : float option;
  transmit_unix : float option;
  extra_bytes : string;
}

type error =
  | Incomplete_header of { length : int }
  | Non_finite_reference

let error_to_string = function
  | Incomplete_header { length } ->
      Printf.sprintf "Incomplete NTP header: expected 48 bytes, got %d" length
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

let timestamp s i =
  { seconds = uint32 s i; fraction = uint32 s (i + 4) }

let era_seconds = 4294967296.0
let epoch_offset = 2208988800.0

let unix_time ~reference_unix t =
  if t.seconds = 0L && t.fraction = 0L then None
  else
    let base = Int64.to_float t.seconds -. epoch_offset in
    let frac = Int64.to_float t.fraction /. era_seconds in
    (* Work modulo an era so adding the epoch offset to a very large finite
       reference cannot overflow. The adjustment is at most half an era. *)
    let r = mod_float reference_unix era_seconds in
    let delta0 = base -. r +. frac in
    let delta = mod_float delta0 era_seconds in
    let delta = if delta < -. (era_seconds /. 2.0) then delta +. era_seconds else delta in
    let delta = if delta >= era_seconds /. 2.0 then delta -. era_seconds else delta in
    Some (reference_unix +. delta)

let parse ~reference_unix s =
  let length = String.length s in
  if length < 48 then Error (Incomplete_header { length })
  else if not (Float.is_finite reference_unix) then Error Non_finite_reference
  else
    let flags = byte s 0 in
    let delay = uint32 s 4 in
    let signed_delay =
      if Int64.compare delay 0x80000000L >= 0
      then Int64.sub delay 0x100000000L
      else delay
    in
    let reference_timestamp = timestamp s 16 in
    let originate_timestamp = timestamp s 24 in
    let receive_timestamp = timestamp s 32 in
    let transmit_timestamp = timestamp s 40 in
    Ok {
      leap_indicator = flags lsr 6;
      version = (flags lsr 3) land 7;
      mode = flags land 7;
      stratum = byte s 1;
      poll = signed_byte s 2;
      precision = signed_byte s 3;
      root_delay = Int64.to_float signed_delay /. 65536.0;
      root_dispersion = Int64.to_float (uint32 s 8) /. 65536.0;
      reference_identifier = String.sub s 12 4;
      reference_timestamp;
      originate_timestamp;
      receive_timestamp;
      transmit_timestamp;
      reference_unix = unix_time ~reference_unix reference_timestamp;
      originate_unix = unix_time ~reference_unix originate_timestamp;
      receive_unix = unix_time ~reference_unix receive_timestamp;
      transmit_unix = unix_time ~reference_unix transmit_timestamp;
      extra_bytes = String.sub s 48 (length - 48);
    }
