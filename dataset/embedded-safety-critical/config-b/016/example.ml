open Temperature_fusion

let string_of_probe = function A -> "A" | B -> "B" | C -> "C"

let print_result = function
  | Available { temperature; probes } ->
      Printf.printf "Disponibile: %.1f C; sonde: %s\n" temperature
        (String.concat ", " (List.map string_of_probe probes))
  | Insufficient { probes } ->
      Printf.printf "Disponibilita insufficiente; sonde: %s\n"
        (String.concat ", " (List.map string_of_probe probes))

let () =
  let fusion = create ~max_age_ms:1000 in
  update fusion A ~timestamp_ms:0L ~temperature:20.;
  update fusion B ~timestamp_ms:100L ~temperature:22.;
  print_result (estimate fusion ~timestamp_ms:500L);
  print_result (estimate fusion ~timestamp_ms:1101L)
