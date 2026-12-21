type point = { time_ms : int64; position : float }
type command = Start | Pause | Resume | Restart
type state = Ready | Running | Paused | Finished
type error = Empty_trajectory | Invalid_times

type t = {
  points : point array;
  mutable state : state;
  mutable elapsed : int64;
  mutable anchor : int64;
}

let create points =
  match points with
  | [] -> Error Empty_trajectory
  | first :: rest ->
      let rec valid previous = function
        | [] -> true
        | p :: tail ->
            Int64.compare p.time_ms previous > 0 && valid p.time_ms tail
      in
      if first.time_ms <> 0L || not (valid first.time_ms rest) then
        Error Invalid_times
      else
        Ok { points = Array.of_list points; state = Ready;
             elapsed = 0L; anchor = 0L }

let duration t = t.points.(Array.length t.points - 1).time_ms

(* Saturate at the trajectory duration without overflowing signed int64,
   including when absolute timestamps span the entire int64 range. *)
let advance t now =
  if t.state = Running then begin
    let remaining = Int64.sub (duration t) t.elapsed in
    let delta = Int64.sub now t.anchor in
    if Int64.unsigned_compare delta remaining >= 0 then begin
      t.elapsed <- duration t;
      t.state <- Finished
    end else
      t.elapsed <- Int64.add t.elapsed delta;
    t.anchor <- now
  end

let start t now =
  t.elapsed <- 0L;
  t.anchor <- now;
  t.state <- if duration t = 0L then Finished else Running

let handle t command now =
  advance t now;
  match command, t.state with
  | Restart, _ -> start t now
  | Start, Ready -> start t now
  | Pause, Running -> t.state <- Paused
  | Resume, Paused -> t.anchor <- now; t.state <- Running
  | _ -> ()

let position t =
  let points = t.points in
  let last = Array.length points - 1 in
  if t.elapsed >= points.(last).time_ms then points.(last).position
  else begin
    let low = ref 0 and high = ref last in
    while !high - !low > 1 do
      let mid = !low + (!high - !low) / 2 in
      if points.(mid).time_ms <= t.elapsed then low := mid
      else high := mid
    done;
    let a = points.(!low) and b = points.(!high) in
    let fraction =
      Int64.to_float (Int64.sub t.elapsed a.time_ms) /.
      Int64.to_float (Int64.sub b.time_ms a.time_ms)
    in
    (* This weighted form avoids overflowing the difference of two finite
       positions with opposite signs. *)
    if fraction <= 0. then a.position
    else if fraction >= 1. then b.position
    else (1. -. fraction) *. a.position +. fraction *. b.position
  end

let sample t now =
  advance t now;
  (position t, t.state)
