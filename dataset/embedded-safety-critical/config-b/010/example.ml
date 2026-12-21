open Thermal_cycle

let get = function Ok x -> x | Error message -> failwith message

let string_of_substate = function
  | Ramp -> "ramp" | Stabilization -> "stabilization" | Holding -> "holding"

let string_of_event = function
  | Cycle_started -> "cycle started"
  | Substate_changed s -> "substate: " ^ string_of_substate s
  | Suspended -> "suspended"
  | Resumed -> "resumed"
  | Phase_completed (_, name) -> "phase completed: " ^ name
  | Cycle_completed -> "cycle completed"

let () =
  let config = { tick_ms = 1000; max_reading_age = 2;
                 probes = ["a"; "b"]; deadband = 0.2 } in
  let phase name target =
    { name; target; rate = 10.; tolerance = 0.5;
      stabilization_ticks = 1; holding_ticks = 2 }
  in
  let state = ref (get (create config [phase "first" 10.; phase "second" 20.])) in
  let run command =
    let next, view, events = get (step !state command) in
    state := next;
    let reasons = List.map (function Operator -> "operator" | Probes_unavailable -> "probes") view.suspension_reasons in
    Printf.printf "tick=%d phase=%s substate=%s suspended=[%s] events=[%s]\n"
      view.tick
      (match view.phase with None -> "-" | Some p -> p.name)
      (match view.substate with None -> "-" | Some s -> string_of_substate s)
      (String.concat "," reasons) (String.concat "; " (List.map string_of_event events))
  in
  let read x = run (Readings ["a", x; "b", x]) in
  read 10.; run Start; run Tick; run Tick;
  (* Holding begins at tick 2. At tick 3 the readings expire. *)
  run Tick; run Pause; read 10.; run Resume;
  (* Leave the band in holding, then stabilize again. *)
  read 8.; run Tick; read 10.; run Tick; run Tick; read 10.; run Tick;
  (* The second phase starts at the current measurement. *)
  read 20.; run Tick; run Tick; read 20.; run Tick; run Tick
