type config = {
  modulus : int;
  scale : float;
  window_us : int64;
}

type error =
  | Invalid_modulus of int
  | Invalid_scale of float
  | Invalid_window of int64
  | Raw_out_of_range of int
  | Non_increasing_timestamp of { previous : int64; received : int64 }
  | Zero_before_first_sample
  | Count_overflow
  | Time_span_overflow

type measurement = {
  displacement : int64;
  position : int64;
  physical_position : float;
  velocity : float option;
}

type point = { time : int64; count : int64 }
type queue = { front : point list; back : point list }
type tracking = {
  raw : int;
  latest : point;
  history : queue;
}
type t = { config : config; tracking : tracking option }

let ( let* ) = Result.bind

let singleton point = { front = [point]; back = [] }

let normalize queue =
  match queue.front with
  | [] -> { front = List.rev queue.back; back = [] }
  | _ -> queue

let enqueue queue point = { queue with back = point :: queue.back }

let rec trim cutoff queue =
  let queue = normalize queue in
  match queue.front with
  | point :: rest when Int64.compare point.time cutoff < 0 ->
      trim cutoff { queue with front = rest }
  | _ -> queue

let checked_add a b =
  if (Int64.compare b 0L > 0 &&
      Int64.compare a (Int64.sub Int64.max_int b) > 0)
     || (Int64.compare b 0L < 0 &&
         Int64.compare a (Int64.sub Int64.min_int b) < 0)
  then Error Count_overflow
  else Ok (Int64.add a b)

let checked_sub error a b =
  if (Int64.compare b 0L > 0 &&
      Int64.compare a (Int64.add Int64.min_int b) < 0)
     || (Int64.compare b 0L < 0 &&
         Int64.compare a (Int64.add Int64.max_int b) > 0)
  then Error error
  else Ok (Int64.sub a b)

let create config =
  if config.modulus < 2 then Error (Invalid_modulus config.modulus)
  else if not (Float.is_finite config.scale) || config.scale <= 0.0 then
    Error (Invalid_scale config.scale)
  else if Int64.compare config.window_us 0L <= 0 then
    Error (Invalid_window config.window_us)
  else Ok { config; tracking = None }

let displacement modulus previous raw =
  let m = Int64.of_int modulus in
  let d = Int64.sub (Int64.of_int raw) (Int64.of_int previous) in
  let half = Int64.div m 2L in
  if Int64.compare d half > 0 then Int64.sub d m
  else if Int64.compare d (Int64.neg half) < 0 then Int64.add d m
  else if Int64.rem m 2L = 0L && d = Int64.neg half then Int64.add d m
  else d

(* Saturare a min_int evita l'underflow senza escludere timestamp validi. *)
let cutoff timestamp window =
  if Int64.compare timestamp (Int64.add Int64.min_int window) < 0 then
    Int64.min_int
  else Int64.sub timestamp window

let make_measurement config displacement position velocity =
  { displacement;
    position;
    physical_position = Int64.to_float position *. config.scale;
    velocity }

let sample state ~timestamp_us ~raw =
  if raw < 0 || raw >= state.config.modulus then Error (Raw_out_of_range raw)
  else
    match state.tracking with
    | None ->
        let latest = { time = timestamp_us; count = 0L } in
        let tracking = { raw; latest; history = singleton latest } in
        Ok ({ state with tracking = Some tracking },
            make_measurement state.config 0L 0L None)
    | Some previous ->
        if Int64.compare timestamp_us previous.latest.time <= 0 then
          Error (Non_increasing_timestamp {
            previous = previous.latest.time; received = timestamp_us })
        else
          let delta = displacement state.config.modulus previous.raw raw in
          let* position = checked_add previous.latest.count delta in
          let latest = { time = timestamp_us; count = position } in
          let history =
            trim (cutoff timestamp_us state.config.window_us)
              (enqueue previous.history latest)
          in
          let* velocity =
            match history.front with
            | [] -> assert false (* Il campione corrente è sempre incluso. *)
            | oldest :: _ ->
                if oldest.time = timestamp_us then Ok None
                else
                  let* elapsed =
                    checked_sub Time_span_overflow timestamp_us oldest.time
                  in
                  let* distance =
                    checked_sub Count_overflow position oldest.count
                  in
                  let counts_per_second =
                    (Int64.to_float distance /. Int64.to_float elapsed) *. 1e6
                  in
                  Ok (Some (counts_per_second *. state.config.scale))
          in
          let tracking = { raw; latest; history } in
          Ok ({ state with tracking = Some tracking },
              make_measurement state.config delta position velocity)

let zero state ~position =
  match state.tracking with
  | None -> Error Zero_before_first_sample
  | Some previous ->
      let latest = { previous.latest with count = position } in
      let tracking =
        { previous with latest; history = singleton latest }
      in
      Ok { state with tracking = Some tracking }
