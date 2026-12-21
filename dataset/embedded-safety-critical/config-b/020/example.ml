open Power_controller

let string_of_state = function
  | Off -> "Off"
  | Qualifying_external -> "Qualifying_external"
  | External -> "External"
  | Transfer_to_battery -> "Transfer_to_battery"
  | Battery -> "Battery"
  | Transfer_to_external -> "Transfer_to_external"

let () =
  let config = {
    external_qualification_ms = 1000L;
    transfer_ms = 200L;
    minimum_percent = 10.;
    low_percent = 25.;
    restore_percent = 40.;
    charge_start_percent = 30.;
    charge_stop_percent = 80.;
  } in
  let controller = match create config with
    | Accepted controller -> controller
    | Invalid_config message -> failwith message
  in
  let sample time_ms external_present battery_percent =
    { time_ms; external_present; battery_percent }
  in
  let events = [
    Start (sample 0L true 50.);
    Tick (sample 1000L true 50.);
    Tick (sample 1500L false 50.);
    Tick (sample 1700L false 50.);
    Tick (sample 2000L true 50.);
    Tick (sample 3000L true 50.);
    Tick (sample 3200L true 50.);
  ] in
  List.iter (fun event ->
    let result = step controller event in
    Printf.printf "%s: external=%b battery=%b charging=%b primary=%b secondary=%b\n"
      (string_of_state result.state) result.external_connection
      result.battery_connection result.charging result.primary_loads
      result.secondary_loads;
    List.iter (fun transition ->
      Printf.printf "  %s -> %s at %Ld ms\n"
        (string_of_state transition.source)
        (string_of_state transition.destination) transition.time_ms
    ) result.transitions
  ) events
