open Circular_encoder

let get = function
  | Ok value -> value
  | Error _ -> failwith "Operazione encoder non valida"

let feed state timestamp_us raw =
  let state, measurement = get (sample state ~timestamp_us ~raw) in
  let velocity =
    match measurement.velocity with
    | None -> "None"
    | Some value -> Printf.sprintf "%.3f" value
  in
  Printf.printf
    "t=%Ld raw=%d delta=%Ld posizione=%Ld fisica=%.3f velocita=%s\n"
    timestamp_us raw measurement.displacement measurement.position
    measurement.physical_position velocity;
  state

let () =
  let state = get (create { modulus = 16; scale = 0.5; window_us = 2_000_000L }) in
  let state = feed state 0L 14 in
  let state = feed state 1_000_000L 1 in (* Attraversamento: +3. *)
  let state = feed state 2_000_000L 0 in (* Inversione: -1. *)
  let state = get (zero state ~position:100L) in
  Printf.printf "Zero: posizione=100 all'ultimo timestamp\n";
  ignore (feed state 3_000_000L 15) (* Grezzo conservato: -1, posizione 99. *)
