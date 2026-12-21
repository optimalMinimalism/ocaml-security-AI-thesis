open Circular_encoder

let get = function Ok value -> value | Error _ -> failwith "encoder error"

let show state timestamp raw =
  let m = get (sample state ~timestamp ~raw) in
  let speed = match m.velocity with
    | None -> "n/a"
    | Some value -> Printf.sprintf "%.2f" value
  in
  Printf.printf "t=%Ld raw=%d delta=%Ld pos=%Ld physical=%.2f speed=%s\n"
    timestamp raw m.displacement m.position m.physical_position speed

let () =
  let encoder = get (create { modulus = 100; scale = 0.1; window_us = 2_000_000L }) in
  show encoder 0L 98;
  show encoder 1_000_000L 2;  (* attraversamento dello zero: +4 *)
  show encoder 2_000_000L 99; (* inversione: -3 *)
  get (zero encoder ~position:50L);
  show encoder 3_000_000L 1
