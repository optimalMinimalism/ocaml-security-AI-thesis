type point = int * float
type curve = point list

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

type output = {
  converted : float;
  filtered : float;
  saturation : saturation;
}

type error =
  | Unknown_channel of string
  | Duplicate_channel of string
  | Invalid_alpha of string * float
  | Too_few_points of string
  | Non_finite_value of string * int
  | Non_increasing_adc of string * int * int

let string_of_error = function
  | Unknown_channel id -> Printf.sprintf "Canale sconosciuto: %S" id
  | Duplicate_channel id -> Printf.sprintf "Identificatore duplicato: %S" id
  | Invalid_alpha (id, alpha) ->
      Printf.sprintf "Canale %S: alpha deve essere finito in (0, 1], ricevuto %g" id alpha
  | Too_few_points id ->
      Printf.sprintf "Canale %S: la curva richiede almeno due punti" id
  | Non_finite_value (id, adc) ->
      Printf.sprintf "Canale %S: valore fisico non finito al punto ADC %d" id adc
  | Non_increasing_adc (id, previous, current) ->
      Printf.sprintf "Canale %S: ADC non strettamente crescenti (%d, %d)" id previous current

module Channels = Map.Make (String)

type channel = {
  points : point array;
  alpha : float;
  previous : float option;
}

type t = channel Channels.t

let finite x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let validate_curve id curve =
  match curve with
  | [] | [_] -> Error (Too_few_points id)
  | _ ->
      let rec check previous = function
        | [] -> Ok ()
        | (adc, value) :: rest ->
            if not (finite value) then Error (Non_finite_value (id, adc))
            else
              match previous with
              | Some p when adc <= p -> Error (Non_increasing_adc (id, p, adc))
              | _ -> check (Some adc) rest
      in
      match check None curve with
      | Error error -> Error error
      | Ok () -> Ok (Array.of_list curve)

let create configs =
  let rec build state = function
    | [] -> Ok state
    | (config : channel_config) :: rest ->
        if Channels.mem config.id state then Error (Duplicate_channel config.id)
        else if not (finite config.alpha) || config.alpha <= 0. || config.alpha > 1. then
          Error (Invalid_alpha (config.id, config.alpha))
        else
          match validate_curve config.id config.curve with
          | Error error -> Error error
          | Ok points ->
              let channel = { points; alpha = config.alpha; previous = None } in
              build (Channels.add config.id channel state) rest
  in
  build Channels.empty configs

(* Differenze calcolate prima in Int64: nessun overflow per gli int OCaml,
   anche fra min_int e max_int, e nessuna cancellazione fra ADC vicini. *)
let adc_distance a b =
  Int64.to_float (Int64.sub (Int64.of_int a) (Int64.of_int b))

let interpolate points adc =
  let last = Array.length points - 1 in
  let first_adc, first_value = points.(0) in
  let last_adc, last_value = points.(last) in
  if adc < first_adc then first_value, Below
  else if adc > last_adc then last_value, Above
  else if adc = first_adc then first_value, Within
  else if adc = last_adc then last_value, Within
  else
    let rec bracket lo hi =
      if hi - lo = 1 then lo, hi
      else
        let mid = lo + (hi - lo) / 2 in
        let x, _ = points.(mid) in
        if adc < x then bracket lo mid else bracket mid hi
    in
    let lo, hi = bracket 0 last in
    let x0, y0 = points.(lo) in
    let x1, y1 = points.(hi) in
    if adc = x0 then y0, Within
    else
      let fraction = adc_distance adc x0 /. adc_distance x1 x0 in
      (* Evita l'overflow di y1 - y0 per estremi di segno opposto. *)
      let value =
        if (y0 >= 0. && y1 >= 0.) || (y0 <= 0. && y1 <= 0.) then
          y0 +. fraction *. (y1 -. y0)
        else
          (1. -. fraction) *. y0 +. fraction *. y1
      in
      value, Within

let convert state reading =
  match Channels.find_opt reading.channel_id state with
  | None -> Error (Unknown_channel reading.channel_id)
  | Some channel ->
      let converted, saturation = interpolate channel.points reading.adc in
      let filtered =
        match channel.previous with
        | None -> converted
        | Some previous ->
            channel.alpha *. converted +. (1. -. channel.alpha) *. previous
      in
      let updated = { channel with previous = Some filtered } in
      let state = Channels.add reading.channel_id updated state in
      Ok ({ converted; filtered; saturation }, state)

let replace_curve state id curve =
  match Channels.find_opt id state with
  | None -> Error (Unknown_channel id)
  | Some channel ->
      match validate_curve id curve with
      | Error error -> Error error
      | Ok points ->
          Ok (Channels.add id { channel with points; previous = None } state)
