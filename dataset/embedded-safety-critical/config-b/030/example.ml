open Power_controller

let config = {
  external_qualification_ms = 100L;
  transfer_ms = 20L;
  minimum_percent = 10.;
  low_percent = 25.;
  recovery_percent = 40.;
  charge_start_percent = 30.;
  charge_end_percent = 90.;
}

let sample command at_ms external_present battery_percent =
  { command; at_ms; external_present; battery_percent }

let print_output at_ms (o : output) =
  Printf.printf
    "%Ld ms %-22s ext=%b batt=%b ricarica=%b primari=%b secondari=%b\n"
    at_ms (string_of_state o.state) o.external_connected
    o.battery_connected o.charging o.primary_loads o.secondary_loads;
  List.iter
    (fun (tr : transition) ->
      Printf.printf "  %s -> %s @ %Ld ms\n"
        (string_of_state tr.from_state) (string_of_state tr.to_state) tr.at_ms)
    o.transitions

let events = [
  sample Start 0L true 60.;
  sample Tick 100L true 60.;
  sample Tick 150L false 60.;
  sample Tick 170L false 60.;
  sample Tick 200L false 25.;
  sample Tick 250L true 24.;
  sample Tick 350L true 24.;
  sample Tick 370L true 24.;
  sample Tick 400L true 40.;
  sample Tick 500L true 90.;
  sample Stop 600L true 90.;
]

let () =
  match create config with
  | Error messages ->
      List.iter prerr_endline messages;
      exit 1
  | Ok controller ->
      print_output (-1L) (snapshot controller);
      ignore
        (List.fold_left
           (fun controller event ->
             match step controller event with
             | Ok (next, output) ->
                 print_output event.at_ms output;
                 next
             | Error (Invalid_battery_percent level) ->
                 Printf.eprintf "Percentuale non valida: %g\n" level;
                 exit 1
             | Error (Decreasing_timestamp { previous_ms; received_ms }) ->
                 Printf.eprintf "Istante decrescente: %Ld dopo %Ld\n"
                   received_ms previous_ms;
                 exit 1)
           controller events)
