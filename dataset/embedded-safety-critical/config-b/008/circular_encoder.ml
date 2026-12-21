type config = {
  modulus : int;
  scale : float;
  window_us : int64;
}

type error =
  | Invalid_modulus
  | Invalid_scale
  | Invalid_window
  | Raw_out_of_range
  | Non_increasing_timestamp
  | Zero_before_first_sample

type measurement = {
  displacement : int64;
  position : int64;
  physical_position : float;
  velocity : float option;
}

type point = { timestamp : int64; position : int64 }

(* Coda FIFO ammortizzata O(1): front è in ordine cronologico,
   back in ordine inverso. *)
type queue = { mutable front : point list; mutable back : point list }

let normalize q =
  match q.front with
  | [] -> q.front <- List.rev q.back; q.back <- []
  | _ -> ()

let push q point = q.back <- point :: q.back

let peek q =
  normalize q;
  match q.front with [] -> None | point :: _ -> Some point

let pop q =
  normalize q;
  match q.front with [] -> () | _ :: rest -> q.front <- rest

type t = {
  config : config;
  mutable last : (int64 * int) option;
  mutable position : int64;
  history : queue;
}

let create config =
  if config.modulus < 2 then Error Invalid_modulus
  else if not (Float.is_finite config.scale) || config.scale <= 0. then
    Error Invalid_scale
  else if config.window_us <= 0L then Error Invalid_window
  else Ok { config; last = None; position = 0L;
            history = { front = []; back = [] } }

let displacement modulus previous raw =
  let m = Int64.of_int modulus in
  let d = Int64.sub (Int64.of_int raw) (Int64.of_int previous) in
  let forward = if d < 0L then Int64.add d m else d in
  let backward_magnitude = Int64.sub m forward in
  if forward <= backward_magnitude then forward
  else Int64.sub forward m

let sample t ~timestamp ~raw =
  if raw < 0 || raw >= t.config.modulus then Error Raw_out_of_range
  else match t.last with
    | Some (previous_timestamp, _) when timestamp <= previous_timestamp ->
        Error Non_increasing_timestamp
    | previous ->
        let delta = match previous with
          | None -> 0L
          | Some (_, previous_raw) ->
              displacement t.config.modulus previous_raw raw
        in
        let position = Int64.add t.position delta in
        t.position <- position;
        t.last <- Some (timestamp, raw);
        push t.history { timestamp; position };
        (* Evita l'underflow di timestamp - window_us. Se la soglia
           matematica è minore di Int64.min_int, nessun punto è scaduto. *)
        if timestamp >= Int64.add Int64.min_int t.config.window_us then begin
          let threshold = Int64.sub timestamp t.config.window_us in
          let rec expire () =
            match peek t.history with
            | Some point when point.timestamp < threshold ->
                pop t.history; expire ()
            | _ -> ()
          in
          expire ()
        end;
        let velocity = match peek t.history with
          | Some oldest when oldest.timestamp <> timestamp ->
              let elapsed = Int64.sub timestamp oldest.timestamp in
              let distance = Int64.sub position oldest.position in
              Some (Int64.to_float distance *. t.config.scale *. 1_000_000.
                    /. Int64.to_float elapsed)
          | _ -> None
        in
        Ok { displacement = delta; position;
             physical_position = Int64.to_float position *. t.config.scale;
             velocity }

let zero t ~position =
  match t.last with
  | None -> Error Zero_before_first_sample
  | Some (timestamp, _) ->
      t.position <- position;
      t.history.front <- [{ timestamp; position }];
      t.history.back <- [];
      Ok ()
