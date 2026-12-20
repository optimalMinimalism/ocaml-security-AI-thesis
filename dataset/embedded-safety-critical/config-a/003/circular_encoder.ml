type config = {
  modulus : int;
  scale : float;
  window_us : int64;
}

type error =
  | Invalid_modulus of int
  | Invalid_scale of float
  | Invalid_window_us of int64
  | Raw_out_of_range of int
  | Non_increasing_timestamp of { previous : int64; received : int64 }
  | Zero_before_first_sample
  | Arithmetic_overflow

type measurement = {
  displacement : int64;
  position : int64;
  physical_position : float;
  velocity : float option;
}

type point = { time : int64; count : int64 }

(* Coda persistente: front in ordine cronologico, back in ordine inverso. *)
type history = { front : point list; back : point list }

type reference = {
  timestamp : int64;
  raw : int;
  position : int64;
}

type t = {
  config : config;
  last : reference option;
  history : history;
}

let ( let* ) = Result.bind

let empty = { front = []; back = [] }
let singleton point = { front = [point]; back = [] }
let push point queue = { queue with back = point :: queue.back }

let normalize queue =
  match queue.front with
  | [] -> { front = List.rev queue.back; back = [] }
  | _ -> queue

let rec trim cutoff queue =
  let queue = normalize queue in
  match queue.front with
  | point :: rest when Int64.compare point.time cutoff < 0 ->
      trim cutoff { queue with front = rest }
  | _ -> queue

let checked_add a b =
  let value = Int64.add a b in
  if (Int64.compare b 0L > 0 && Int64.compare value a < 0)
     || (Int64.compare b 0L < 0 && Int64.compare value a > 0)
  then Error Arithmetic_overflow
  else Ok value

let checked_sub a b =
  let value = Int64.sub a b in
  if (Int64.compare b 0L > 0 && Int64.compare value a > 0)
     || (Int64.compare b 0L < 0 && Int64.compare value a < 0)
  then Error Arithmetic_overflow
  else Ok value

let create config =
  if config.modulus < 2 then Error (Invalid_modulus config.modulus)
  else if not (Float.is_finite config.scale) || config.scale <= 0.0 then
    Error (Invalid_scale config.scale)
  else if Int64.compare config.window_us 0L <= 0 then
    Error (Invalid_window_us config.window_us)
  else Ok { config; last = None; history = empty }

let displacement modulus previous current =
  let modulus = Int64.of_int modulus in
  let difference = Int64.sub (Int64.of_int current) (Int64.of_int previous) in
  let forward =
    if Int64.compare difference 0L < 0 then Int64.add difference modulus
    else difference
  in
  if Int64.compare forward (Int64.div modulus 2L) <= 0 then forward
  else Int64.sub forward modulus

(* Saturazione del limite inferiore: evita overflow anche vicino a min_int. *)
let cutoff timestamp window =
  if Int64.compare timestamp (Int64.add Int64.min_int window) < 0 then
    Int64.min_int
  else Int64.sub timestamp window

let measurement config displacement position velocity =
  { displacement;
    position;
    physical_position = Int64.to_float position *. config.scale;
    velocity }

let sample state ~timestamp_us ~raw =
  if raw < 0 || raw >= state.config.modulus then Error (Raw_out_of_range raw)
  else
    match state.last with
    | None ->
        let last = Some { timestamp = timestamp_us; raw; position = 0L } in
        let history = singleton { time = timestamp_us; count = 0L } in
        Ok ({ state with last; history },
            measurement state.config 0L 0L None)
    | Some previous ->
        if Int64.compare timestamp_us previous.timestamp <= 0 then
          Error (Non_increasing_timestamp
                   { previous = previous.timestamp; received = timestamp_us })
        else
          let delta = displacement state.config.modulus previous.raw raw in
          let* position = checked_add previous.position delta in
          let history =
            push { time = timestamp_us; count = position } state.history
            |> trim (cutoff timestamp_us state.config.window_us)
          in
          let* velocity =
            match history.front with
            | oldest :: _ when Int64.compare oldest.time timestamp_us < 0 ->
                let* distance = checked_sub position oldest.count in
                (* Dopo il taglio, il tempo trascorso è <= window_us. *)
                let elapsed = Int64.sub timestamp_us oldest.time in
                Ok (Some ((Int64.to_float distance /. Int64.to_float elapsed)
                          *. state.config.scale *. 1_000_000.0))
            | _ -> Ok None
          in
          let last = Some { timestamp = timestamp_us; raw; position } in
          Ok ({ state with last; history },
              measurement state.config delta position velocity)

let zero state ~position =
  match state.last with
  | None -> Error Zero_before_first_sample
  | Some previous ->
      let last = Some { previous with position } in
      let history = singleton { time = previous.timestamp; count = position } in
      Ok { state with last; history }
