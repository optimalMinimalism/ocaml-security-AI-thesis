type config = {
  modulus : int;
  scale : float;
  window_us : int64;
}

type error =
  | Invalid_config
  | Raw_out_of_range
  | Non_increasing_timestamp
  | No_sample

type measurement = {
  displacement : int64;
  position : int64;
  physical_position : float;
  velocity : float option;
}

type point = { timestamp : int64; position : int64 }

type t = {
  config : config;
  mutable last_raw : int option;
  mutable last_timestamp : int64;
  mutable position : int64;
  points : point Queue.t;
}

let create config =
  if config.modulus < 2 || config.window_us <= 0L
     || not (Float.is_finite config.scale) || config.scale <= 0.0
  then Error Invalid_config
  else
    Ok { config; last_raw = None; last_timestamp = 0L; position = 0L;
         points = Queue.create () }

let sample state ~timestamp_us ~raw =
  if raw < 0 || raw >= state.config.modulus then Error Raw_out_of_range
  else match state.last_raw with
  | Some _ when timestamp_us <= state.last_timestamp ->
      Error Non_increasing_timestamp
  | previous ->
      let displacement =
        match previous with
        | None -> 0L
        | Some old_raw ->
            let modulus = Int64.of_int state.config.modulus in
            let difference = Int64.sub (Int64.of_int raw) (Int64.of_int old_raw) in
            let forward =
              if difference < 0L then Int64.add difference modulus else difference
            in
            let backward = Int64.sub forward modulus in
            if forward <= Int64.neg backward then forward else backward
      in
      let position = Int64.add state.position displacement in
      state.last_raw <- Some raw;
      state.last_timestamp <- timestamp_us;
      state.position <- position;
      Queue.add { timestamp = timestamp_us; position } state.points;
      (* Avoid underflow when the mathematical window start is below min_int. *)
      let can_subtract =
        timestamp_us >= Int64.add Int64.min_int state.config.window_us
      in
      if can_subtract then begin
        let cutoff = Int64.sub timestamp_us state.config.window_us in
        while (Queue.peek state.points).timestamp < cutoff do
          ignore (Queue.take state.points)
        done
      end;
      let oldest = Queue.peek state.points in
      let velocity =
        if oldest.timestamp = timestamp_us then None
        else
          let elapsed = Int64.sub timestamp_us oldest.timestamp in
          let distance = Int64.sub position oldest.position in
          Some (Int64.to_float distance *. state.config.scale *. 1_000_000.0
                /. Int64.to_float elapsed)
      in
      Ok { displacement; position;
           physical_position = Int64.to_float position *. state.config.scale;
           velocity }

let zero state ~position =
  match state.last_raw with
  | None -> Error No_sample
  | Some _ ->
      state.position <- position;
      Queue.clear state.points;
      Queue.add { timestamp = state.last_timestamp; position } state.points;
      Ok ()
