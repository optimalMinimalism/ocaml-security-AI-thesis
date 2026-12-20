type phase = {
  name : string;
  target : float;
  rate : float;
  tolerance : float;
  stabilization_ticks : int;
  holding_ticks : int;
}

type recipe = phase list

type config = {
  tick_period_ms : int;
  max_reading_age_ticks : int;
  enabled_probes : string list;
  deadband : float;
}

type command =
  | Readings of (string * float) list
  | Tick
  | Start
  | Pause
  | Resume

type status = Inactive | Active | Completed

type substate = Ramp | Stabilization | Holding

type suspension_reason = Operator_pause | Probes_unavailable

type phase_info = { index : int; definition : phase }

type snapshot = {
  tick : int;
  status : status;
  phase : phase_info option;
  substate : substate option;
  suspension_reasons : suspension_reason list;
  process_temperature : float option;
  reference : float option;
  stabilization_count : int;
  holding_count : int;
  heater : bool;
  fan : bool;
}

type event =
  | Cycle_started
  | Phase_started of phase_info
  | Substate_changed of {
      from_phase : int;
      from_substate : substate;
      to_phase : int;
      to_substate : substate;
    }
  | Suspended of suspension_reason list
  | Resumed
  | Phase_completed of phase_info
  | Cycle_completed

module Probe_map = Map.Make (String)
module Probe_set = Set.Make (String)

type reading = { value : float; at_tick : int }

type progress = {
  phase_index : int;
  mode : substate;
  setpoint : float;
  stable_ticks : int;
  held_ticks : int;
}

type lifecycle = Idle | Running of progress | Finished of progress

type t = {
  config : config;
  phases : phase array;
  enabled : Probe_set.t;
  readings : reading Probe_map.t;
  now : int;
  operator_paused : bool;
  lifecycle : lifecycle;
}

let finite x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let positive_finite x = finite x && x > 0.

let create config recipe =
  let rec validate_probes seen = function
    | [] -> Ok seen
    | id :: rest ->
        if id = "" then Error "Il nome di una sonda non può essere vuoto"
        else if Probe_set.mem id seen then
          Error (Printf.sprintf "Sonda abilitata duplicata: %S" id)
        else validate_probes (Probe_set.add id seen) rest
  in
  let rec validate_phases index = function
    | [] -> Ok ()
    | p :: rest ->
        if not (finite p.target) then
          Error (Printf.sprintf "Fase %d: obiettivo non finito" index)
        else if not (positive_finite p.rate) then
          Error (Printf.sprintf "Fase %d: velocità non positiva o non finita" index)
        else if not (positive_finite p.tolerance) then
          Error (Printf.sprintf "Fase %d: tolleranza non positiva o non finita" index)
        else if p.stabilization_ticks <= 0 || p.holding_ticks <= 0 then
          Error (Printf.sprintf "Fase %d: le durate devono essere positive" index)
        else validate_phases (index + 1) rest
  in
  if config.tick_period_ms <= 0 then Error "Periodo del tick non positivo"
  else if config.max_reading_age_ticks < 0 then Error "Età massima negativa"
  else if not (positive_finite config.deadband) then
    Error "Banda morta non positiva o non finita"
  else if config.enabled_probes = [] then Error "Nessuna sonda abilitata"
  else if recipe = [] then Error "Ricetta vuota"
  else
    match validate_probes Probe_set.empty config.enabled_probes with
    | Error message -> Error message
    | Ok enabled ->
        match validate_phases 0 recipe with
        | Error message -> Error message
        | Ok () ->
            Ok {
              config;
              phases = Array.of_list recipe;
              enabled;
              readings = Probe_map.empty;
              now = 0;
              operator_paused = false;
              lifecycle = Idle;
            }

(* Media incrementale pesata: evita la somma diretta di temperature
   potenzialmente prossime al massimo float. Il clamp gestisce anche
   l'eventuale overflow dovuto agli arrotondamenti della somma pesata. *)
let extend_mean mean count value =
  if count = 0 then value
  else
    let n = float_of_int (count + 1) in
    let candidate = mean *. (float_of_int count /. n) +. value /. n in
    let low = min mean value and high = max mean value in
    max low (min high candidate)

let process_temperature t =
  let rec collect count mean = function
    | [] -> Some mean
    | id :: rest ->
        match Probe_map.find_opt id t.readings with
        | Some reading
          when t.now - reading.at_tick <= t.config.max_reading_age_ticks ->
            collect (count + 1) (extend_mean mean count reading.value) rest
        | _ -> None
  in
  collect 0 0. t.config.enabled_probes

let reasons t temperature =
  match t.lifecycle with
  | Idle | Finished _ -> []
  | Running _ ->
      let operator = if t.operator_paused then [Operator_pause] else [] in
      match temperature with
      | Some _ -> operator
      | None -> operator @ [Probes_unavailable]

let phase_info t p =
  { index = p.phase_index; definition = t.phases.(p.phase_index) }

let snapshot t =
  let temperature = process_temperature t in
  let suspension_reasons = reasons t temperature in
  let status, progress =
    match t.lifecycle with
    | Idle -> Inactive, None
    | Running p -> Active, Some p
    | Finished p -> Completed, Some p
  in
  let heater, fan =
    match t.lifecycle, temperature, suspension_reasons with
    | Running p, Some measured, [] ->
        measured < p.setpoint -. t.config.deadband,
        measured > p.setpoint +. t.config.deadband
    | _ -> false, false
  in
  {
    tick = t.now;
    status;
    phase = Option.map (phase_info t) progress;
    substate = Option.map (fun p -> p.mode) progress;
    suspension_reasons;
    process_temperature = temperature;
    reference = Option.map (fun p -> p.setpoint) progress;
    stabilization_count =
      (match progress with None -> 0 | Some p -> p.stable_ticks);
    holding_count = (match progress with None -> 0 | Some p -> p.held_ticks);
    heater;
    fan;
  }

let suspension_events before after =
  let old_reasons = reasons before (process_temperature before) in
  let new_reasons = reasons after (process_temperature after) in
  match old_reasons, new_reasons with
  | [], (_ :: _ as current) -> [Suspended current]
  | _ :: _, [] -> [Resumed]
  | _ -> []

let change_event old_progress new_progress =
  Substate_changed {
    from_phase = old_progress.phase_index;
    from_substate = old_progress.mode;
    to_phase = new_progress.phase_index;
    to_substate = new_progress.mode;
  }

let within_band measured phase =
  abs_float (measured -. phase.target) <= phase.tolerance

let advance t =
  match t.lifecycle, process_temperature t with
  | Running p, Some measured when reasons t (Some measured) = [] ->
      let phase = t.phases.(p.phase_index) in
      let continue next events =
        { t with lifecycle = Running next }, events
      in
      begin match p.mode with
      | Ramp ->
          let distance =
            phase.rate *. (float_of_int t.config.tick_period_ms /. 1000.)
          in
          let reference =
            if p.setpoint < phase.target then
              min phase.target (p.setpoint +. distance)
            else if p.setpoint > phase.target then
              max phase.target (p.setpoint -. distance)
            else phase.target
          in
          if reference = phase.target then
            let next = {
              p with setpoint = reference; mode = Stabilization;
                     stable_ticks = 0;
            } in
            continue next [change_event p next]
          else continue { p with setpoint = reference } []
      | Stabilization ->
          let stable_ticks =
            if within_band measured phase then p.stable_ticks + 1 else 0
          in
          if stable_ticks >= phase.stabilization_ticks then
            let next = { p with stable_ticks; mode = Holding } in
            continue next [change_event p next]
          else continue { p with stable_ticks } []
      | Holding ->
          if not (within_band measured phase) then
            let next = { p with mode = Stabilization; stable_ticks = 0 } in
            continue next [change_event p next]
          else
            let next = { p with held_ticks = p.held_ticks + 1 } in
            if next.held_ticks < phase.holding_ticks then continue next []
            else
              let completed_event = Phase_completed (phase_info t next) in
              if p.phase_index + 1 = Array.length t.phases then
                { t with lifecycle = Finished next },
                [completed_event; Cycle_completed]
              else
                let following = {
                  phase_index = p.phase_index + 1;
                  mode = Ramp;
                  setpoint = measured;
                  stable_ticks = 0;
                  held_ticks = 0;
                } in
                continue following [
                  completed_event;
                  Phase_started (phase_info t following);
                  change_event p following;
                ]
      end
  | _ -> t, []

let update_readings t updates =
  let rec loop seen readings = function
    | [] -> Ok { t with readings }
    | (id, value) :: rest ->
        if not (Probe_set.mem id t.enabled) then
          Error (Printf.sprintf "Sonda sconosciuta: %S" id)
        else if Probe_set.mem id seen then
          Error (Printf.sprintf "Sonda duplicata nel comando Readings: %S" id)
        else if not (finite value) then
          Error (Printf.sprintf "Lettura non finita per la sonda %S" id)
        else
          loop (Probe_set.add id seen)
            (Probe_map.add id { value; at_tick = t.now } readings) rest
  in
  loop Probe_set.empty t.readings updates

let step t command =
  let finish next events = Ok (next, snapshot next, events) in
  match command with
  | Readings updates ->
      begin match update_readings t updates with
      | Error message -> Error message
      | Ok next -> finish next (suspension_events t next)
      end
  | Tick ->
      if t.now = max_int then Error "Overflow del tempo logico"
      else
        let aged = { t with now = t.now + 1 } in
        let events = suspension_events t aged in
        let next, progression_events = advance aged in
        finish next (events @ progression_events)
  | Start ->
      begin match t.lifecycle with
      | Running _ -> Error "Start non ammesso: ciclo già attivo"
      | Finished _ -> Error "Start non ammesso: ciclo completato"
      | Idle ->
          match process_temperature t with
          | None -> Error "Start richiede letture recenti di tutte le sonde"
          | Some measured ->
              let progress = {
                phase_index = 0;
                mode = Ramp;
                setpoint = measured;
                stable_ticks = 0;
                held_ticks = 0;
              } in
              let next = { t with lifecycle = Running progress } in
              finish next [Cycle_started; Phase_started (phase_info t progress)]
      end
  | Pause | Resume ->
      begin match t.lifecycle with
      | Idle | Finished _ ->
          Error "Pause e Resume sono ammessi soltanto durante un ciclo attivo"
      | Running _ ->
          let paused = match command with Pause -> true | _ -> false in
          let next = { t with operator_paused = paused } in
          finish next (suspension_events t next)
      end
