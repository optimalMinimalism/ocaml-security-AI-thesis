type raw_timestamp = {
  seconds : int64;
  fraction : int64;
}

type timestamp = {
  raw : raw_timestamp;
  unix : float option;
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
  extra_bytes : string;
}

type error =
  | Incomplete_header of { length : int; required : int }
  | Non_finite_reference of float

let string_of_error = function
  | Incomplete_header { length; required } ->
      Printf.sprintf
        "Intestazione NTP incompleta: %d byte disponibili, almeno %d necessari"
        length required
  | Non_finite_reference value ->
      Printf.sprintf "Riferimento Unix non finito: %g" value

let finite x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let byte s offset = Char.code s.[offset]

let signed_byte s offset =
  let value = byte s offset in
  if value land 0x80 = 0 then value else value - 256

let uint32_be s offset =
  let open Int64 in
  logor (shift_left (of_int (byte s offset)) 24)
    (logor (shift_left (of_int (byte s (offset + 1))) 16)
       (logor (shift_left (of_int (byte s (offset + 2))) 8)
          (of_int (byte s (offset + 3)))))

let era_seconds = 4294967296.
let half_era = 2147483648.
let epoch_offset = 2208988800.

let to_unix ~reference_unix raw =
  if raw.seconds = 0L && raw.fraction = 0L then None
  else
    let base =
      (Int64.to_float raw.seconds -. epoch_offset)
      +. (Int64.to_float raw.fraction /. era_seconds)
    in
    (* Riduciamo prima il riferimento modulo l'era. Non convertiamo il
       numero dell'era in un intero e non sottraiamo due float enormi:
       anche i riferimenti finiti estremi restano gestibili. *)
    let reference_remainder = mod_float reference_unix era_seconds in
    let delta = mod_float (base -. reference_remainder) era_seconds in
    let delta =
      if delta >= half_era then delta -. era_seconds
      else if delta < -.half_era then delta +. era_seconds
      else delta
    in
    (* L'intervallo [-era/2, era/2) sceglie il passato nelle parità. *)
    Some (reference_unix +. delta)

let read_timestamp ~reference_unix s offset =
  let raw = {
    seconds = uint32_be s offset;
    fraction = uint32_be s (offset + 4);
  } in
  { raw; unix = to_unix ~reference_unix raw }

let parse ~reference_unix s =
  if not (finite reference_unix) then
    Error (Non_finite_reference reference_unix)
  else if String.length s < 48 then
    Error (Incomplete_header { length = String.length s; required = 48 })
  else
    let flags = byte s 0 in
    let delay_bits = uint32_be s 4 in
    let signed_delay =
      if Int64.compare delay_bits 2147483648L >= 0 then
        Int64.sub delay_bits 4294967296L
      else delay_bits
    in
    Ok {
      leap_indicator = flags lsr 6;
      version = (flags lsr 3) land 7;
      mode = flags land 7;
      stratum = byte s 1;
      poll = signed_byte s 2;
      precision = signed_byte s 3;
      root_delay = Int64.to_float signed_delay /. 65536.;
      root_dispersion = Int64.to_float (uint32_be s 8) /. 65536.;
      reference_identifier = String.sub s 12 4;
      reference_timestamp = read_timestamp ~reference_unix s 16;
      originate_timestamp = read_timestamp ~reference_unix s 24;
      receive_timestamp = read_timestamp ~reference_unix s 32;
      transmit_timestamp = read_timestamp ~reference_unix s 40;
      extra_bytes = String.sub s 48 (String.length s - 48);
    }
