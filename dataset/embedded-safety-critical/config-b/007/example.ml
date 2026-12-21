open Adc_calibration

let get = function
  | Ok value -> value
  | Error message -> failwith message

let show state adc =
  let output, state = get (convert state { channel_id = "sensore"; adc }) in
  let saturation = match output.saturation with
    | Below -> "Below"
    | Within -> "Within"
    | Above -> "Above"
  in
  Printf.printf "ADC=%d convertito=%.2f filtrato=%.2f saturazione=%s\n"
    adc output.converted output.filtered saturation;
  state

let () =
  let state = get (create [
    { id = "sensore"; curve = [(0, 0.0); (100, 10.0)]; alpha = 0.5 }
  ]) in
  let state = show state 50 in
  let state = show state 150 in
  let state = show state (-10) in
  let state = get (replace_curve state "sensore" [(0, 20.0); (100, 0.0)]) in
  ignore (show state 50)
