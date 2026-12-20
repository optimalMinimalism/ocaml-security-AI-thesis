open Adc_calibration

let unwrap = function
  | Ok value -> value
  | Error message -> failwith message

let saturation_name = function
  | Below -> "Below"
  | Within -> "Within"
  | Above -> "Above"

let show state channel_id adc =
  let measurement, next = unwrap (convert state { channel_id; adc }) in
  Printf.printf "%s ADC=%d converted=%.2f filtered=%.2f saturation=%s\n"
    measurement.channel_id adc measurement.converted measurement.filtered
    (saturation_name measurement.saturation);
  next

let () =
  let initial =
    unwrap
      (create
         [ { id = "temperature";
             curve = [ (100, 0.0); (500, 40.0); (900, 80.0) ];
             alpha = 0.5 };
           { id = "pressure";
             curve = [ (0, 10.0); (1000, 0.0) ];
             alpha = 1.0 } ])
  in
  let state = show initial "temperature" 300 in
  let state = show state "temperature" 500 in
  let state = show state "temperature" 0 in
  let state = show state "temperature" 1000 in
  let state = show state "pressure" 250 in
  let state =
    unwrap
      (replace_curve state "temperature" [ (100, 100.0); (900, 20.0) ])
  in
  (* Dopo la sostituzione il filtro riparte dal nuovo valore convertito. *)
  let state = show state "temperature" 500 in
  let state = show state "temperature" 900 in
  (* Un errore non altera lo stato disponibile al chiamante. *)
  (match replace_curve state "temperature" [ (100, 0.0) ] with
   | Error message -> Printf.printf "Errore atteso: %s\n" message
   | Ok _ -> failwith "La curva non valida doveva essere rifiutata");
  ignore (show state "temperature" 500)
