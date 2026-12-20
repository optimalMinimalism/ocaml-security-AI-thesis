open Circular_encoder

let error_message = function
  | Invalid_modulus value -> Printf.sprintf "Modulo non valido: %d" value
  | Invalid_scale value -> Printf.sprintf "Scala non valida: %g" value
  | Invalid_window_us value -> Printf.sprintf "Finestra non valida: %Ld" value
  | Raw_out_of_range value -> Printf.sprintf "Lettura fuori dominio: %d" value
  | Non_increasing_timestamp { previous; received } ->
      Printf.sprintf "Timestamp non crescente: %Ld dopo %Ld" received previous
  | Zero_before_first_sample -> "Azzeramento prima del primo campione"
  | Arithmetic_overflow -> "Overflow dei conteggi int64"

let unwrap = function
  | Ok value -> value
  | Error error -> failwith (error_message error)

let read state timestamp_us raw =
  let state, value = unwrap (sample state ~timestamp_us ~raw) in
  let velocity =
    match value.velocity with
    | None -> "None"
    | Some speed -> Printf.sprintf "%.3f" speed
  in
  Printf.printf
    "t=%Ld raw=%d delta=%Ld posizione=%Ld fisica=%.3f velocita=%s\n"
    timestamp_us raw value.displacement value.position
    value.physical_position velocity;
  state

let () =
  let state = unwrap (create { modulus = 16; scale = 0.5; window_us = 200_000L }) in
  let state = read state 0L 14 in
  let state = read state 100_000L 1 in
  let state = read state 200_000L 3 in
  let state = read state 300_000L 2 in
  let state = unwrap (zero state ~position:100L) in
  Printf.printf "Zero: posizione assegnata a 100 al tempo 300000 us\n";
  let state = read state 400_000L 1 in
  ignore (read state 700_000L 2)
