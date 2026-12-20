open Circular_encoder

let get = function Ok x -> x | Error _ -> failwith "Errore inatteso"
let near a b = assert (Float.abs (a -. b) < 1e-9)
let velocity expected m =
  match m.velocity with Some v -> near v expected | None -> assert false

let () =
  let fresh = get (create { modulus = 16; scale = 0.5; window_us = 2_000_000L }) in
  assert (zero fresh ~position:0L = Error Zero_before_first_sample);
  let s, m = get (sample fresh ~timestamp_us:0L ~raw:14) in
  assert (m.position = 0L && m.displacement = 0L && m.velocity = None);
  let s, m = get (sample s ~timestamp_us:1_000_000L ~raw:1) in
  assert (m.displacement = 3L && m.position = 3L);
  velocity 1.5 m;
  let s, m = get (sample s ~timestamp_us:2_000_000L ~raw:0) in
  assert (m.displacement = -1L && m.position = 2L);
  velocity 0.5 m; (* Il campione esattamente sul limite è incluso. *)
  let _, m = get (sample s ~timestamp_us:3_000_000L ~raw:15) in
  velocity (-0.5) m;
  let reset = get (zero s ~position:100L) in
  let _, m = get (sample reset ~timestamp_us:3_000_000L ~raw:15) in
  assert (m.position = 99L && m.displacement = -1L);
  near m.physical_position 49.5;
  velocity (-0.5) m;
  let _, m = get (sample reset ~timestamp_us:5_000_001L ~raw:0) in
  assert (m.velocity = None);
  assert (sample reset ~timestamp_us:3_000_000L ~raw:16 = Error (Raw_out_of_range 16));
  (match sample reset ~timestamp_us:2_000_000L ~raw:0 with
   | Error (Non_increasing_timestamp _) -> ()
   | _ -> assert false);
  let tie = get (create { modulus = 8; scale = 1.; window_us = 10L }) in
  let tie, _ = get (sample tie ~timestamp_us:0L ~raw:6) in
  let tie, m = get (sample tie ~timestamp_us:1L ~raw:2) in
  assert (m.displacement = 4L);
  let _, m = get (sample tie ~timestamp_us:2L ~raw:6) in
  assert (m.displacement = 4L);
  let odd = get (create { modulus = 5; scale = 1.; window_us = 10L }) in
  let odd, _ = get (sample odd ~timestamp_us:Int64.min_int ~raw:4) in
  let _, m = get (sample odd ~timestamp_us:(Int64.succ Int64.min_int) ~raw:1) in
  assert (m.displacement = 2L);
  velocity 2_000_000. m;
  let high = get (zero reset ~position:Int64.max_int) in
  assert (sample high ~timestamp_us:3_000_000L ~raw:1 = Error Count_overflow);
  assert (create { modulus = 1; scale = 1.; window_us = 1L } = Error (Invalid_modulus 1));
  (match create { modulus = 2; scale = Float.infinity; window_us = 1L } with
   | Error (Invalid_scale _) -> () | _ -> assert false);
  assert (create { modulus = 2; scale = 1.; window_us = 0L } = Error (Invalid_window 0L));
  print_endline "Test superati"
