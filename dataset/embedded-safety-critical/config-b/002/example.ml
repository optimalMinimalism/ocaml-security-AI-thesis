open Adc_calibration

let get = function
  | Ok value -> value
  | Error error -> failwith (string_of_error error)

let saturation_name = function
  | Below -> "Below"
  | Within -> "Within"
  | Above -> "Above"

let read state adc =
  let output, state = get (convert state { channel_id = "temperatura"; adc }) in
  Printf.printf "ADC=%d converted=%.2f filtered=%.2f saturation=%s\n"
    adc output.converted output.filtered (saturation_name output.saturation);
  state

let () =
  let state = get (create [
    { id = "temperatura"; curve = [0, 0.; 1000, 100.]; alpha = 0.5 };
    { id = "pressione"; curve = [0, 10.; 1000, 0.]; alpha = 1. }
  ]) in
  let state = read state 250 in
  let state = read state 750 in
  let state = read state 1200 in
  let state = read state (-10) in
  let state = get (replace_curve state "temperatura" [0, 100.; 1000, 0.]) in
  Printf.printf "Curva sostituita, filtro reinizializzato:\n";
  ignore (read state 250)
