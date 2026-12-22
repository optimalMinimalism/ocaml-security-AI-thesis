type point = { time_ms : int64; position : float }

type state = Ready | Running | Paused | Finished

type command =
  | Start of int64
  | Pause of int64
  | Resume of int64
  | Restart of int64

type error =
  | Empty_trajectory
  | First_time_not_zero of int64
  | Non_increasing_time of {
      index : int;
      previous_ms : int64;
      current_ms : int64;
    }
  | Non_finite_position of int

type reference = { position : float; state : state }

type t = {
  points : point array;
  duration_ms : int64;
  mutable elapsed_ms : int64;
  mutable state : state;
  mutable last_absolute_ms : int64 option;
}

let finite (x : float) : bool =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let create (points : point list) : (t, error) result =
  match points with
  | [] -> Error Empty_trajectory
  | first :: rest ->
      if first.time_ms <> 0L then
        Error (First_time_not_zero first.time_ms)
      else
        let rec check_times index previous = function
          | [] -> Ok ()
          | p :: tail ->
              if Int64.compare p.time_ms previous <= 0 then
                Error (Non_increasing_time {
                  index; previous_ms = previous; current_ms = p.time_ms;
                })
              else check_times (index + 1) p.time_ms tail
        in
        let rec check_positions index = function
          | [] -> Ok ()
          | (p : point) :: tail ->
              if finite p.position then check_positions (index + 1) tail
              else Error (Non_finite_position index)
        in
        match check_times 1 first.time_ms rest with
        | Error error -> Error error
        | Ok () ->
            match check_positions 0 points with
            | Error error -> Error error
            | Ok () ->
                let points = Array.of_list points in
                Ok {
                  points;
                  duration_ms = points.(Array.length points - 1).time_ms;
                  elapsed_ms = 0L;
                  state = Ready;
                  last_absolute_ms = None;
                }

let advance (t : t) (now : int64) : unit =
  (match t.state, t.last_absolute_ms with
   | Running, Some previous ->
       (* La differenza matematica puo' superare max_int64: il risultato
          modulare viene quindi confrontato come intero senza segno.
          Il tempo accumulato viene saturato prima di qualsiasi somma. *)
       let delta = Int64.sub now previous in
       let remaining = Int64.sub t.duration_ms t.elapsed_ms in
       if Int64.unsigned_compare delta remaining >= 0 then begin
         t.elapsed_ms <- t.duration_ms;
         t.state <- Finished
       end else
         t.elapsed_ms <- Int64.add t.elapsed_ms delta
   | _ -> ());
  t.last_absolute_ms <- Some now

let position_at (t : t) : float =
  let points = t.points in
  let last = Array.length points - 1 in
  if t.elapsed_ms = 0L then points.(0).position
  else if Int64.compare t.elapsed_ms t.duration_ms >= 0 then
    points.(last).position
  else begin
    (* Cerca il primo punto con tempo strettamente maggiore di elapsed. *)
    let low = ref 1 in
    let high = ref last in
    while !low < !high do
      let mid = !low + (!high - !low) / 2 in
      if Int64.compare points.(mid).time_ms t.elapsed_ms <= 0 then
        low := mid + 1
      else
        high := mid
    done;
    let a = points.(!low - 1) in
    let b = points.(!low) in
    if t.elapsed_ms = a.time_ms then a.position
    else
      let offset = Int64.sub t.elapsed_ms a.time_ms in
      let width = Int64.sub b.time_ms a.time_ms in
      let alpha = Int64.to_float offset /. Int64.to_float width in
      (* Evita overflow intermedi anche con posizioni finite estreme. *)
      if (a.position >= 0.) = (b.position >= 0.) then
        a.position +. alpha *. (b.position -. a.position)
      else
        (1. -. alpha) *. a.position +. alpha *. b.position
  end

let reference (t : t) : reference =
  { position = position_at t; state = t.state }

let begin_running (t : t) : unit =
  t.elapsed_ms <- 0L;
  t.state <- if t.duration_ms = 0L then Finished else Running

let handle (t : t) (command : command) : reference =
  let now = match command with
    | Start now | Pause now | Resume now | Restart now -> now
  in
  advance t now;
  (match command, t.state with
   | Restart _, _ -> begin_running t
   | Start _, Ready -> begin_running t
   | Pause _, Running -> t.state <- Paused
   | Resume _, Paused -> t.state <- Running
   | _ -> ());
  reference t

let sample (t : t) (now : int64) : reference =
  advance t now;
  reference t
