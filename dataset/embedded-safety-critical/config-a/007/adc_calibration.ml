type curve = (int * float) list

type channel_config = {
  id : string;
  curve : curve;
  alpha : float;
}

type saturation = Below | Within | Above

type reading = {
  channel_id : string;
  adc : int;
}

type output = {
  converted : float;
  filtered : float;
  saturation : saturation;
}

module Channels = Map.Make (String)

type channel = {
  points : (int * float) array;
  alpha : float;
  previous : float option;
}

type t = channel Channels.t

let finite x = Float.is_finite x

let validate_curve id curve =
  match curve with
  | [] | [_] -> Error (Printf.sprintf "Channel %S: curve must contain at least two points" id)
  | _ ->
      let rec check previous = function
        | [] -> Ok (Array.of_list curve)
        | (adc, value) :: rest ->
            if not (finite value) then
              Error (Printf.sprintf "Channel %S: curve values must be finite" id)
            else match previous with
              | Some p when adc <= p ->
                  Error (Printf.sprintf "Channel %S: ADC values must be strictly increasing" id)
              | _ -> check (Some adc) rest
      in
      check None curve

let create configs =
  let rec add channels = function
    | [] -> Ok channels
    | config :: rest ->
        if Channels.mem config.id channels then
          Error (Printf.sprintf "Duplicate channel identifier %S" config.id)
        else if not (finite config.alpha) || config.alpha <= 0.0 || config.alpha > 1.0 then
          Error (Printf.sprintf "Channel %S: alpha must be finite and in (0, 1]" config.id)
        else
          match validate_curve config.id config.curve with
          | Error e -> Error e
          | Ok points ->
              let channel = { points; alpha = config.alpha; previous = None } in
              add (Channels.add config.id channel channels) rest
  in
  add Channels.empty configs

(* Int64 subtraction avoids overflow for the full range of OCaml ints. *)
let distance high low =
  Int64.to_float (Int64.sub (Int64.of_int high) (Int64.of_int low))

let interpolate points adc =
  let last = Array.length points - 1 in
  let first_adc, first_value = points.(0) in
  let last_adc, last_value = points.(last) in
  if adc < first_adc then (first_value, Below)
  else if adc > last_adc then (last_value, Above)
  else if adc = first_adc then (first_value, Within)
  else if adc = last_adc then (last_value, Within)
  else
    let rec search lo hi =
      if hi - lo = 1 then (lo, hi)
      else
        let mid = lo + (hi - lo) / 2 in
        let x, _ = points.(mid) in
        if adc < x then search lo mid else search mid hi
    in
    let lo, hi = search 0 last in
    let x0, y0 = points.(lo) in
    let x1, y1 = points.(hi) in
    if adc = x0 then (y0, Within)
    else
      let fraction = distance adc x0 /. distance x1 x0 in
      (* A weighted sum avoids overflowing y1 - y0 for opposite extremes. *)
      (((1.0 -. fraction) *. y0) +. (fraction *. y1), Within)

let convert state reading =
  match Channels.find_opt reading.channel_id state with
  | None -> Error (Printf.sprintf "Unknown channel %S" reading.channel_id)
  | Some channel ->
      let converted, saturation = interpolate channel.points reading.adc in
      let filtered =
        match channel.previous with
        | None -> converted
        | Some previous ->
            channel.alpha *. converted +. (1.0 -. channel.alpha) *. previous
      in
      let updated = { channel with previous = Some filtered } in
      Ok ({ converted; filtered; saturation },
          Channels.add reading.channel_id updated state)

let replace_curve state id curve =
  match Channels.find_opt id state with
  | None -> Error (Printf.sprintf "Unknown channel %S" id)
  | Some channel ->
      match validate_curve id curve with
      | Error e -> Error e
      | Ok points ->
          Ok (Channels.add id { channel with points; previous = None } state)
