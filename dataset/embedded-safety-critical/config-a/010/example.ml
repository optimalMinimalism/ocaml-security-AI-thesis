open Thermal_cycle

let get = function Ok x -> x | Error e -> failwith e
let show_event = function
  | Started -> "started"
  | Substate_changed Ramp -> "ramp"
  | Substate_changed Stabilization -> "stabilization"
  | Substate_changed Hold -> "hold"
  | Suspended -> "suspended"
  | Resumed -> "resumed"
  | Phase_completed n -> "phase completed: " ^ n
  | Cycle_completed -> "cycle completed"

let () =
  let config = { tick_ms = 1000; max_reading_age = 2;
                 probes = ["a"; "b"]; deadband = 0.1 } in
  let phase name target = { name; target; rate = 10.; tolerance = 0.5;
                            stabilization_ticks = 1; hold_ticks = 2 } in
  let state = ref (get (create config [phase "one" 10.; phase "two" 20.])) in
  let run command =
    let next, s, events = get (step !state command) in
    state := next;
    Printf.printf "tick=%d operator=%b probes=%b hold=%d events=[%s]\n"
      s.tick (List.mem Operator s.suspensions) (List.mem Probes s.suspensions)
      s.hold_count (String.concat ", " (List.map show_event events))
  in
  let readings v = run (Readings ["a", v; "b", v]) in
  readings 10.; run Start; run Tick; run Tick;
  (* At tick 3 the readings expire; operator pause overlaps the probe suspension. *)
  run Tick; run Pause; readings 10.; run Resume;
  (* Enter hold, accumulate one tick, then leave the tolerance band. *)
  run Tick; readings 12.; run Tick; readings 10.; run Tick;
  readings 10.; run Tick; run Tick;
  (* The second phase starts at the current measurement. *)
  readings 20.; run Tick; run Tick; run Tick; readings 20.; run Tick
