open Temperature_fusion

let probe_name = function A -> "A" | B -> "B" | C -> "C"

let print_result at_ms result =
  let names probes = String.concat ", " (List.map probe_name probes) in
  match result with
  | Available { temperature; probes } ->
      Printf.printf "%Ld ms: %.2f C; sonde: [%s]\n"
        at_ms temperature (names probes)
  | Insufficient { probes } ->
      Printf.printf "%Ld ms: disponibilita' insufficiente; sonde: [%s]\n"
        at_ms (names probes)

let () =
  let fusion = create ~max_age_ms:1000 in
  update fusion ~probe:A ~at_ms:0L ~temperature:20.;
  update fusion ~probe:B ~at_ms:100L ~temperature:22.;
  update fusion ~probe:C ~at_ms:200L ~temperature:80.;
  print_result 200L (estimate fusion ~at_ms:200L);
  print_result 1000L (estimate fusion ~at_ms:1000L);
  print_result 1101L (estimate fusion ~at_ms:1101L);
  print_result 1201L (estimate fusion ~at_ms:1201L)
