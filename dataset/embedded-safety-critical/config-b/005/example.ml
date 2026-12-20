open Thermal_cycle

let substate_name = function
  | None -> "-"
  | Some Ramp -> "Rampa"
  | Some Stabilization -> "Stabilizzazione"
  | Some Holding -> "Mantenimento"

let reason_name = function Operator -> "operatore" | Probes -> "sonde"

let event_name = function
  | Started -> "avvio"
  | Substate_changed { phase_index; previous; current } ->
      Printf.sprintf "fase %d: %s -> %s" phase_index
        (substate_name previous) (substate_name current)
  | Suspended rs -> "sospensione: " ^ String.concat "," (List.map reason_name rs)
  | Resumed -> "ripresa"
  | Phase_completed (i, name) -> Printf.sprintf "fase %d completata (%s)" i name
  | Cycle_completed -> "ciclo completato"

let get = function Ok x -> x | Error e -> failwith e

let () =
  let config = {
    tick_ms = 1000; max_reading_age = 2;
    enabled_probes = ["A"; "B"]; deadband = 0.2;
  } in
  let phase name target = {
    name; target; rate = 10.; tolerance = 0.5;
    stabilization_ticks = 1; holding_ticks = 2;
  } in
  let state = ref (get (create config [phase "Prima" 20.; phase "Seconda" 22.])) in
  let send label command =
    let next, view, events = get (step !state command) in
    state := next;
    Printf.printf "%s | tick=%d %s sospensioni=[%s] stab=%d hold=%d heater=%b fan=%b\n"
      label view.tick (substate_name view.substate)
      (String.concat "," (List.map reason_name view.suspension_reasons))
      view.stabilization_count view.holding_count view.heater view.fan;
    List.iter (fun event -> Printf.printf "  %s\n" (event_name event)) events;
    view
  in
  let run label command = ignore (send label command) in
  let readings value = Readings ["A", value; "B", value] in
  run "Misura iniziale" (readings 20.);
  run "Avvio" Start;
  run "Rampa -> Stabilizzazione" Tick;
  run "Stabilizzazione -> Mantenimento" Tick;
  let stale = send "Letture scadute (eta 3 > 2)" Tick in
  assert (stale.suspension_reasons = [Probes]);
  let overlap = send "Pausa sovrapposta" Pause in
  assert (overlap.suspension_reasons = [Operator; Probes]);
  let refreshed = send "Sonde ripristinate, pausa ancora attiva" (readings 20.) in
  assert (refreshed.suspension_reasons = [Operator]);
  run "Ripresa operatore" Resume;
  let holding = send "Primo tick di mantenimento" Tick in
  assert (holding.holding_count = 1);
  run "Temperatura fuori banda" (readings 18.);
  let back = send "Ritorno a Stabilizzazione" Tick in
  assert (back.substate = Some Stabilization && back.holding_count = 1);
  run "Temperatura recuperata" (readings 20.);
  run "Nuova stabilizzazione" Tick;
  run "Aggiornamento letture" (readings 20.);
  let second = send "Fine prima fase" Tick in
  assert (second.phase_index = Some 1 && second.substate = Some Ramp);
  run "Rampa seconda fase" Tick;
  run "Temperatura seconda fase" (readings 22.);
  run "Stabilizzazione seconda fase" Tick;
  run "Mantenimento seconda fase: 1" Tick;
  run "Aggiornamento finale" (readings 22.);
  let final = send "Mantenimento seconda fase: 2" Tick in
  assert (final.lifecycle = Completed && not final.heater && not final.fan)
