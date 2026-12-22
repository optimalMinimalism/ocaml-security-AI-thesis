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
  | Incomplete_header of { expected : int; actual : int }
  | Non_finite_reference

let error_to_string = function
  | Incomplete_header { expected; actual } ->
      Printf.sprintf
        "Intestazione NTP incompleta: attesi almeno %d byte, ricevuti %d"
        expected actual
  | Non_finite_reference ->
      "Il riferimento temporale Unix deve essere finito"

let era_seconds = 4294967296.
let era_seconds_i64 = 4294967296L
let half_era_i64 = 2147483648L
let epoch_offset = 2208988800L

let unsigned_byte s offset = Char.code s.[offset]

let signed_byte s offset =
  let value = unsigned_byte s offset in
  if value land 128 = 0 then value else value - 256

let unsigned_word s offset =
  let result = ref 0L in
  for i = 0 to 3 do
    result :=
      Int64.logor (Int64.shift_left !result 8)
        (Int64.of_int (unsigned_byte s (offset + i)))
  done;
  !result

let signed_fixed s offset =
  let bits = unsigned_word s offset in
  let signed =
    if Int64.compare bits half_era_i64 >= 0 then
      Int64.sub bits era_seconds_i64
    else bits
  in
  Int64.to_float signed /. 65536.

let unsigned_fixed s offset =
  Int64.to_float (unsigned_word s offset) /. 65536.

(* Division euclidienne, y compris pour un dividende négatif. *)
let divide_era value =
  let quotient = Int64.div value era_seconds_i64 in
  let remainder = Int64.rem value era_seconds_i64 in
  if Int64.compare remainder 0L < 0 then
    (Int64.pred quotient, Int64.add remainder era_seconds_i64)
  else (quotient, remainder)

let timestamp_to_unix ~reference_unix raw =
  if raw.seconds = 0L && raw.fraction = 0L then None
  else
    let base_seconds = Int64.sub raw.seconds epoch_offset in
    let fraction = Int64.to_float raw.fraction /. era_seconds in
    (* Separare il riferimento in ere e resto evita conversioni in int64
       di valori arbitrariamente grandi. Il resto conserva il segno. *)
    let reference_remainder = mod_float reference_unix era_seconds in
    let reference_era =
      (reference_unix -. reference_remainder) /. era_seconds
    in
    let reference_whole = floor reference_remainder in
    let reference_fraction = reference_remainder -. reference_whole in
    let difference_whole =
      Int64.sub (Int64.of_float reference_whole) base_seconds
    in
    let difference_fraction = reference_fraction -. fraction in
    (* Normalizzare la parte frazionaria prima del confronto mantiene
       distinguibili anche timestamp a un tick dalla parità fra due ere. *)
    let difference_whole, difference_fraction =
      if difference_fraction < 0. then
        (Int64.pred difference_whole, difference_fraction +. 1.)
      else (difference_whole, difference_fraction)
    in
    let lower_shift, remainder = divide_era difference_whole in
    let comparison = Int64.compare remainder half_era_i64 in
    let shift =
      if comparison > 0 || (comparison = 0 && difference_fraction > 0.)
      then Int64.succ lower_shift
      else lower_shift
    in
    let era = reference_era +. Int64.to_float shift in
    Some ((era *. era_seconds +. Int64.to_float base_seconds) +. fraction)

let read_timestamp ~reference_unix s offset =
  let raw = {
    seconds = unsigned_word s offset;
    fraction = unsigned_word s (offset + 4);
  } in
  { raw; unix = timestamp_to_unix ~reference_unix raw }

let parse ~reference_unix s =
  match classify_float reference_unix with
  | FP_nan | FP_infinite -> Error Non_finite_reference
  | FP_normal | FP_subnormal | FP_zero ->
      let length = String.length s in
      if length < 48 then
        Error (Incomplete_header { expected = 48; actual = length })
      else
        let flags = unsigned_byte s 0 in
        Ok {
          leap_indicator = flags lsr 6;
          version = (flags lsr 3) land 7;
          mode = flags land 7;
          stratum = unsigned_byte s 1;
          poll = signed_byte s 2;
          precision = signed_byte s 3;
          root_delay = signed_fixed s 4;
          root_dispersion = unsigned_fixed s 8;
          reference_identifier = String.sub s 12 4;
          reference_timestamp = read_timestamp ~reference_unix s 16;
          originate_timestamp = read_timestamp ~reference_unix s 24;
          receive_timestamp = read_timestamp ~reference_unix s 32;
          transmit_timestamp = read_timestamp ~reference_unix s 40;
          extra_bytes = String.sub s 48 (length - 48);
        }
