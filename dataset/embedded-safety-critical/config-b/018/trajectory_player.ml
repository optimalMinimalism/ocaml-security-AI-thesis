type point = { time : int64; position : float }

type status = Ready | Running | Paused | Finished

type command = Start | Pause | Resume | Restart

type error = Empty_trajectory | Invalid_times | Invalid_position

type t = {
  points : point array;
  duration : int64;
  mutable status : status;
  mutable elapsed : int64;
  mutable anchor : int64;
}

let finite x =
  match classify_float x with
  | FP_normal | FP_subnormal | FP_zero -> true
  | FP_infinite | FP_nan -> false

let create points =
  match points with
  | [] -> Error Empty_trajectory
  | first :: rest ->
      let rec validate previous = function
        | [] -> Ok ()
        | p :: tail ->
            if Int64.compare p.time previous <= 0 then Error Invalid_times
            else if not (finite p.position) then Error Invalid_position
            else validate p.time tail
      in
      if first.time <> 0L then Error Invalid_times
      else if not (finite first.position) then Error Invalid_position
      else
        match validate first.time rest with
        | Error e -> Error e
        | Ok () ->
            let points = Array.of_list points in
            let duration = points.(Array.length points - 1).time in
            Ok { points; duration; status = Ready; elapsed = 0L; anchor = 0L }

(* The unsigned difference of two ordered signed timestamps may exceed
   Int64.max_int. A negative wrapped difference therefore exceeds every
   possible nonnegative trajectory duration. *)
let advance t now =
  if t.status = Running then begin
    let delta = Int64.sub now t.anchor in
    let remaining = Int64.sub t.duration t.elapsed in
    if Int64.compare delta 0L < 0 || Int64.compare delta remaining >= 0 then begin
      t.elapsed <- t.duration;
      t.status <- Finished
    end else begin
      t.elapsed <- Int64.add t.elapsed delta;
      t.anchor <- now
    end
  end

let start t now =
  t.elapsed <- 0L;
  t.anchor <- now;
  t.status <- if t.duration = 0L then Finished else Running

let handle t command now =
  advance t now;
  match command, t.status with
  | Restart, _ -> start t now
  | Start, Ready -> start t now
  | Pause, Running -> t.status <- Paused
  | Resume, Paused -> t.anchor <- now; t.status <- Running
  | _ -> ()

let position_at t elapsed =
  let points = t.points in
  let last = Array.length points - 1 in
  if Int64.compare elapsed points.(last).time >= 0 then points.(last).position
  else begin
    let lo = ref 0 and hi = ref last in
    while !hi - !lo > 1 do
      let mid = !lo + ((!hi - !lo) / 2) in
      if Int64.compare points.(mid).time elapsed <= 0 then lo := mid
      else hi := mid
    done;
    let a = points.(!lo) and b = points.(!hi) in
    let fraction =
      Int64.to_float (Int64.sub elapsed a.time)
      /. Int64.to_float (Int64.sub b.time a.time)
    in
    (* This weighted form avoids overflowing the difference between two
       finite positions of opposite sign. *)
    if fraction <= 0. then a.position
    else if fraction >= 1. then b.position
    else (1. -. fraction) *. a.position +. fraction *. b.position
  end

let sample t now =
  advance t now;
  (position_at t t.elapsed, t.status)
