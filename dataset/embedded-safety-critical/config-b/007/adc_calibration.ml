type point = int * float

type channel_config = {
  id : string;
  curve : point list;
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
  points : point array;
  alpha : float;
  previous : float option;
}

type t = channel Channels.t

let finite x = Float.is_finite x

let validate_curve id curve =
  let invalid message = Error (Printf.sprintf "Canale %S: %s" id message) in
  match curve with
  | [] | [_] -> invalid "la curva deve contenere almeno due punti"
  | (first_adc, first_value) :: rest ->
      if not (finite first_value) then
        invalid "i valori fisici devono essere finiti"
      else
        let rec check previous = function
          | [] -> Ok (Array.of_list curve)
          | (adc, value) :: tail ->
              if adc <= previous then
                invalid "i valori ADC devono essere strettamente crescenti"
              else if not (finite value) then
                invalid "i valori fisici devono essere finiti"
              else check adc tail
        in
        check first_adc rest

let create configs =
  let rec add channels = function
    | [] -> Ok channels
    | config :: rest ->
        if Channels.mem config.id channels then
          Error (Printf.sprintf "Identificatore di canale duplicato: %S" config.id)
        else if not (finite config.alpha) || config.alpha <= 0.0 || config.alpha > 1.0 then
          Error (Printf.sprintf "Canale %S: alpha deve essere finito e appartenere a (0, 1]" config.id)
        else
          match validate_curve config.id config.curve with
          | Error _ as error -> error
          | Ok points ->
              let channel = { points; alpha = config.alpha; previous = None } in
              add (Channels.add config.id channel channels) rest
  in
  add Channels.empty configs

(* Differenza non negativa tra interi ordinati, senza overflow intero. *)
let distance high low =
  if low < 0 && high >= 0 then
    float_of_int high +. (0.0 -. float_of_int low)
  else
    float_of_int (high - low)

(* Una combinazione convessa evita overflow nella differenza tra valori
   fisici finiti di segno opposto. *)
let blend weight left right =
  if weight <= 0.0 then left
  else if weight >= 1.0 then right
  else if (left < 0.0 && right > 0.0) || (left > 0.0 && right < 0.0) then
    (1.0 -. weight) *. left +. weight *. right
  else
    left +. weight *. (right -. left)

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
      (blend weight low_value high_value, Within)

let convert state reading =
  match Channels.find_opt reading.channel_id state with
  | None -> Error (Printf.sprintf "Canale sconosciuto: %S" reading.channel_id)
  | Some channel ->
      let converted, saturation = interpolate channel.points reading.adc in
      let filtered =
        match channel.previous with
        | None -> converted
        | Some previous -> blend channel.alpha previous converted
      in
      let updated = { channel with previous = Some filtered } in
      Ok ({ converted; filtered; saturation },
          Channels.add reading.channel_id updated state)

let replace_curve state id curve =
  match Channels.find_opt id state with
  | None -> Error (Printf.sprintf "Canale sconosciuto: %S" id)
  | Some channel ->
      match validate_curve id curve with
      | Error _ as error -> error
      | Ok points ->
          Ok (Channels.add id { channel with points; previous = None } state)
