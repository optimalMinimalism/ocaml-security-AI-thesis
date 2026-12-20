type curve = (int * float) list

type channel_config = {
  id : string;
  curve : curve;
  alpha : float;
}

type reading = {
  channel_id : string;
  adc : int;
}

type saturation = Below | Within | Above

type measurement = {
  channel_id : string;
  converted : float;
  filtered : float;
  saturation : saturation;
}

type error = string

module Channels = Map.Make (String)

type channel = {
  points : (int * float) array;
  alpha : float;
  previous : float option;
}

type t = channel Channels.t

let finite x =
  match classify_float x with
  | FP_normal | FP_subnormal | FP_zero -> true
  | FP_infinite | FP_nan -> false

let validate_curve id (curve : curve) =
  let rec check previous index = function
    | [] -> Ok ()
    | (adc, physical) :: rest ->
        if not (finite physical) then
          Error
            (Printf.sprintf
               "Canale %S: valore fisico non finito al punto %d."
               id index)
        else
          match previous with
          | Some previous_adc when adc <= previous_adc ->
              Error
                (Printf.sprintf
                   "Canale %S: ADC non strettamente crescente al punto %d."
                   id index)
          | _ -> check (Some adc) (index + 1) rest
  in
  match curve with
  | [] | [_] ->
      Error
        (Printf.sprintf "Canale %S: la curva richiede almeno due punti." id)
  | _ ->
      match check None 1 curve with
      | Error message -> Error message
      | Ok () -> Ok (Array.of_list curve)

let create (configs : channel_config list) =
  let rec build channels = function
    | [] -> Ok channels
    | (config : channel_config) :: rest ->
        if Channels.mem config.id channels then
          Error (Printf.sprintf "Identificatore duplicato: %S." config.id)
        else if
          not (finite config.alpha)
          || config.alpha <= 0.0
          || config.alpha > 1.0
        then
          Error
            (Printf.sprintf
               "Canale %S: alpha deve essere finito e appartenere a (0, 1]."
               config.id)
        else
          match validate_curve config.id config.curve with
          | Error message -> Error message
          | Ok points ->
              let channel =
                { points; alpha = config.alpha; previous = None }
              in
              build (Channels.add config.id channel channels) rest
  in
  build Channels.empty configs

(* Combinazione convessa: evita la sottrazione di float di segno opposto,
   che potrebbe traboccare anche con estremi finiti. *)
let blend left right weight =
  if weight <= 0.0 then left
  else if weight >= 1.0 then right
  else if (left >= 0.0 && right >= 0.0)
          || (left <= 0.0 && right <= 0.0)
  then left +. weight *. (right -. left)
  else (1.0 -. weight) *. left +. weight *. right

(* La differenza fra due int OCaml entra in int64 anche agli estremi
   dell'intervallo degli int: non sottrarre direttamente gli int. *)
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
    let rec search low high =
      if high - low = 1 then (low, high)
      else
        let middle = low + (high - low) / 2 in
        let middle_adc, _ = points.(middle) in
        if adc < middle_adc then search low middle
        else search middle high
    in
    let low, high = search 0 last in
    let low_adc, low_value = points.(low) in
    let high_adc, high_value = points.(high) in
    if adc = low_adc then (low_value, Within)
    else
      let weight = distance adc low_adc /. distance high_adc low_adc in
      (blend low_value high_value weight, Within)

let convert (state : t) (reading : reading) =
  match Channels.find_opt reading.channel_id state with
  | None ->
      Error (Printf.sprintf "Canale sconosciuto: %S." reading.channel_id)
  | Some channel ->
      let converted, saturation = interpolate channel.points reading.adc in
      let filtered =
        match channel.previous with
        | None -> converted
        | Some previous ->
            (* Forma numericamente stabile della formula
               alpha * converted + (1 - alpha) * previous. *)
            blend previous converted channel.alpha
      in
      let measurement : measurement =
        { channel_id = reading.channel_id; converted; filtered; saturation }
      in
      let updated = { channel with previous = Some filtered } in
      Ok (measurement, Channels.add reading.channel_id updated state)

let replace_curve (state : t) id curve =
  match Channels.find_opt id state with
  | None -> Error (Printf.sprintf "Canale sconosciuto: %S." id)
  | Some channel ->
      match validate_curve id curve with
      | Error message -> Error message
      | Ok points ->
          let updated = { channel with points; previous = None } in
          Ok (Channels.add id updated state)
