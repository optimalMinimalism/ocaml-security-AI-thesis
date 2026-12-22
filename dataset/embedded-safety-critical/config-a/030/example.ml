open Power_controller

let string_of_state = function
  | Off -> "Off"
  | Qualifying_external -> "Qualifying_external"
  | External -> "External"
  | Transfer_to_battery -> "Transfer_to_battery"
  | Battery -> "Battery"
  | Transfer_to_external -> "Transfer_to_external"

let print_output at_ms (o : output) =
  Printf.printf
    "%Ld ms: %-22s ext=%b batt=%b ricarica=%b primari=%b secondari=%b\n"
    at_ms (string_of_state o.state) o.external_connected o.battery_connected
    o.charging o.primary_loads o.secondary_loads;
  List.iter
    (fun (tr : transition) ->
      Printf.printf "  %s -> %s @ %Ld ms\n"
        (string_of_state tr.source) (string_of_state tr.destination) tr.at_ms)
    o.transitions

let sample at_ms external_present battery_percent =
  { at_ms; external_present; battery_percent }

let () =
  let config = {
    external_qualification_ms = 1000L;
    transfer_ms = 200L;
    minimum_percent = 10.;
    low_percent = 25.;
    restore_percent = 40.;
    charge_start_percent = 60.;
    charge_end_percent = 90.;
  } in
  let initial =
    match create config with
    | Ok controller -> controller
    | Error _ -> failwith "Configurazione non conforme"
  in
  print_output 0L (snapshot initial);
  let events = [
    Start (sample 0L true 55.);
    Tick (sample 999L true 55.);
    Tick (sample 1000L true 55.);
    Tick (sample 1500L false 50.);
    Tick (sample 1699L false 50.);
    Tick (sample 1700L false 50.);
    Tick (sample 2000L false 25.);
    Tick (sample 2500L false 30.);
    Tick (sample 3000L true 30.);
    Tick (sample 4000L true 30.);
    Tick (sample 4200L true 30.);
    Tick (sample 5000L true 40.);
    Tick (sample 6000L true 90.);
    Stop (sample 6200L true 90.);
  ] in
  ignore (List.fold_left
    (fun controller event ->
      let next, output = step controller event in
      let s = match event with Start s | Stop s | Tick s -> s in
      print_output s.at_ms output;
      next)
    initial events)
