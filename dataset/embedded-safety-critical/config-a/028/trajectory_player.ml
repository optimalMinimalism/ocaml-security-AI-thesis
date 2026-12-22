type point = {
  time_ms : int64;
  position : float;
}

type command =
  | Start of int64
  | Pause of int64
  | Resume of int64
  | Restart of int64

type state = Ready | Running | Paused | Finished

type error =
  | Empty_trajectory
  | First_time_not_zero of int64
  | Non_increasing_time of {
      index : int;
      previous_ms : int64;
      current_ms : int64;
    }
  | Non_finite_position of int

type sample = {
  position : float;
  state : state;
}

type t = {
  points : point array;
  duration_ms : int64;
  mutable elapsed_ms : int64;
  mutable anchor_ms : int64;
  mutable state : state;
}

let finite x =
  match Float.classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let create (points : point list) : (t, error) result =
  let rec validate index previous = function
    | [] -> Ok ()
    | (p : point) :: rest ->
        if Int64.compare p.time_ms previous <= 0 then
          Error (Non_increasing_time {
            index;
            previous_ms = previous;
            current_ms = p.time_ms;
          })
        else if not (finite p.position) then
          Error (Non_finite_position index)
        else
          validate (index + 1) p.time_ms rest
  in
  match points with
  | [] -> Error Empty_trajectory
  | (first : point) :: rest ->
      if first.time_ms <> 0L then
        Error (First_time_not_zero first.time_ms)
      else if not (finite first.position) then
        Error (Non_finite_position 0)
      else
        match validate 1 first.time_ms rest with
        | Error error -> Error error
        | Ok () ->
            let points = Array.of_list points in
            Ok {
              points;
              duration_ms = points.(Array.length points - 1).time_ms;
              elapsed_ms = 0L;
              anchor_ms = 0L;
              state = Ready;
            }

let advance (t : t) (at : int64) : unit =
  match t.state with
  | Ready | Paused | Finished -> ()
  | Running ->
      let remaining = Int64.sub t.duration_ms t.elapsed_ms in
      (* La differenza fra istanti ordinati può superare Int64.max_int.
         La sottrazione modulo 2^64 e il confronto unsigned preservano
         l'intero intervallo possibile fra due istanti int64. *)
      let delta = Int64.sub at t.anchor_ms in
      if Int64.unsigned_compare delta remaining >= 0 then begin
        t.elapsed_ms <- t.duration_ms;
        t.state <- Finished
      end else
        t.elapsed_ms <- Int64.add t.elapsed_ms delta;
      t.anchor_ms <- at

let begin_running (t : t) (at : int64) : unit =
  t.anchor_ms <- at;
  t.state <- if t.elapsed_ms = t.duration_ms then Finished else Running

let handle (t : t) (command : command) : unit =
  let at =
    match command with
    | Start at | Pause at | Resume at | Restart at -> at
  in
  advance t at;
  match command, t.state with
  | Restart _, _ ->
      t.elapsed_ms <- 0L;
      begin_running t at
  | Start _, Ready -> begin_running t at
  | Pause _, Running -> t.state <- Paused
  | Resume _, Paused -> begin_running t at
  | _ -> ()

let interpolate (a : float) (b : float) (weight : float) : float =
  if weight <= 0. then a
  else if weight >= 1. then b
  else if (a >= 0. && b >= 0.) || (a <= 0. && b <= 0.) then
    (* Con segni uguali la differenza non può traboccare. *)
    a +. weight *. (b -. a)
  else
    (* Con segni opposti evitiamo di calcolare b - a. *)
    (1. -. weight) *. a +. weight *. b

let reference (t : t) : float =
  let last = Array.length t.points - 1 in
  if t.elapsed_ms = 0L then t.points.(0).position
  else if t.elapsed_ms >= t.duration_ms then t.points.(last).position
  else begin
    (* Cerca l'intervallo [lo, hi] con tempi che racchiudono elapsed_ms. *)
    let rec search lo hi =
      if hi - lo = 1 then lo, hi
      else
        let middle = lo + (hi - lo) / 2 in
        if t.points.(middle).time_ms <= t.elapsed_ms then
          search middle hi
        else
          search lo middle
    in
    let lo, hi = search 0 last in
    let a = t.points.(lo) in
    let b = t.points.(hi) in
    let offset = Int64.sub t.elapsed_ms a.time_ms in
    let span = Int64.sub b.time_ms a.time_ms in
    let weight = Int64.to_float offset /. Int64.to_float span in
    interpolate a.position b.position weight
  end

let sample (t : t) ~(at : int64) : sample =
  advance t at;
  { position = reference t; state = t.state }
