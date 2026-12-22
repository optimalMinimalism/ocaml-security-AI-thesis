open Temperature_fusion

let probe_name = function A -> "A" | B -> "B" | C -> "C"

let show at_ms result =
  let names probes = String.concat ", " (List.map probe_name probes) in
  match result with
  | Available { temperature; probes } ->
      Printf.printf "%Ld ms: %.2f °C; sonde [%s]\n"
        at_ms temperature (names probes)
  | Insufficient { probes } ->
      Printf.printf "%Ld ms: disponibilità insufficiente; sonde [%s]\n"
        at_ms (names probes)

let () =
  let fusion = create ~max_age_ms:100 in
  update fusion A ~at_ms:0L ~temperature:20.;
  update fusion B ~at_ms:5L ~temperature:22.;
  update fusion C ~at_ms:10L ~temperature:40.;
  show 10L (estimate fusion ~at_ms:10L);
  show 105L (estimate fusion ~at_ms:105L);
  show 106L (estimate fusion ~at_ms:106L);
  show 111L (estimate fusion ~at_ms:111L)
