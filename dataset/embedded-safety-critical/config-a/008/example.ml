let get = function
  | Ok value -> value
  | Error _ -> failwith "encoder error"

let print_measurement label (m : Circular_encoder.measurement) =
  let velocity = match m.velocity with
    | None -> "None"
    | Some v -> Printf.sprintf "%.2f" v
  in
  Printf.printf "%s: delta=%Ld position=%Ld physical=%.2f velocity=%s\n"
    label m.displacement m.position m.physical_position velocity

let () =
  let encoder = get (Circular_encoder.create {
    modulus = 100; scale = 0.1; window_us = 2_000_000L
  }) in
  let read label timestamp_us raw =
    print_measurement label (get (Circular_encoder.sample encoder ~timestamp_us ~raw))
  in
  read "initial" 0L 98;
  read "wrap forward" 1_000_000L 2;
  read "reverse" 2_000_000L 99;
  get (Circular_encoder.zero encoder ~position:500L);
  read "after zero" 3_000_000L 1
