open Adc_calibration

let get = function Ok x -> x | Error message -> failwith message

let show state adc =
  let result, state = get (convert state { channel_id = "sensor"; adc }) in
  let saturation = match result.saturation with
    | Below -> "Below" | Within -> "Within" | Above -> "Above"
  in
  Printf.printf "ADC=%d converted=%.2f filtered=%.2f saturation=%s\n"
    adc result.converted result.filtered saturation;
  state

let () =
  let state = get (create [
    { id = "sensor"; curve = [(0, 0.0); (100, 10.0)]; alpha = 0.5 }
  ]) in
  let state = show state 50 in
  let state = show state 150 in
  let state = show state (-10) in
  let state = get (replace_curve state "sensor" [(0, 20.0); (100, 0.0)]) in
  ignore (show state 50)
(* Esecuzione: dune exec ./example.exe *)
