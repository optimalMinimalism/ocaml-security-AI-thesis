open Power_controller

let state_name = function
  | Off -> "Off"
  | Qualifying_external -> "Qualifying_external"
  | External -> "External"
  | Transfer_to_battery -> "Transfer_to_battery"
  | Battery -> "Battery"
  | Transfer_to_external -> "Transfer_to_external"

let () =
  let config = {
    external_qualification_ms = 1000L; transfer_ms = 500L;
    minimum = 5.; low = 20.; restore = 30.;
    charge_start = 40.; charge_end = 80.;
  } in
  let controller = match create config with
    | Accepted controller -> controller
    | Invalid_config reason -> failwith reason
  in
  let sample at_ms external_present battery_percent =
    { at_ms; external_present; battery_percent }
  in
  let events = [
    Start (sample 0L true 35.);
    Tick (sample 1000L true 35.);
    Tick (sample 2000L false 35.);
    Tick (sample 2500L false 35.);
    Tick (sample 3000L true 35.);
    Tick (sample 4000L true 35.);
    Tick (sample 4500L true 35.);
  ] in
  List.iter (fun event ->
    let o = step controller event in
    Printf.printf "%s external=%b battery=%b charging=%b primary=%b secondary=%b\n"
      (state_name o.state) o.external_connected o.battery_connected o.charging
      o.primary_loads o.secondary_loads;
    List.iter (fun tr -> Printf.printf "  %s -> %s at %Ld ms\n"
      (state_name tr.source) (state_name tr.destination) tr.at_ms) o.transitions
  ) events
