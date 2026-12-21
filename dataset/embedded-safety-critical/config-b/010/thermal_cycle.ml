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
  tick_ms : int;
  max_reading_age : int;
  probes : string list;
  deadband : float;
}

type command = Readings of (string * float) list | Tick | Start | Pause | Resume

type substate = Ramp | Stabilization | Holding

type status = Idle | Active | Completed

type suspension_reason = Operator | Probes_unavailable

type snapshot = {
  tick : int;
  status : status;
  phase_index : int option;
  phase : phase option;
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
  | Substate_changed of substate
  | Suspended
  | Resumed
  | Phase_completed of int * string
  | Cycle_completed

type reading = { value : float; at : int }

type t = {
  config : config;
  phases : phase array;
  readings : (string * reading option) list;
  tick : int;
  status : status;
  index : int;
  substate : substate;
  reference : float;
  stabilization_count : int;
  holding_count : int;
  operator_pause : bool;
}

let finite x = match classify_float x with FP_nan | FP_infinite -> false | _ -> true
let positive x = finite x && x > 0.

let duplicates xs =
  let rec loop seen = function
    | [] -> false
    | x :: rest -> List.mem x seen || loop (x :: seen) rest
  in
  loop [] xs

let create config recipe =
  let invalid_phase p =
    p.name = "" || not (finite p.target) || not (positive p.rate)
    || not (positive p.tolerance) || p.stabilization_ticks <= 0
    || p.holding_ticks <= 0
  in
  if config.tick_ms <= 0 then Error "tick_ms must be positive"
  else if config.max_reading_age < 0 then Error "max_reading_age must be nonnegative"
  else if config.probes = [] then Error "at least one probe is required"
  else if List.exists (( = ) "") config.probes then Error "probe names must be nonempty"
  else if duplicates config.probes then Error "duplicate configured probe"
  else if not (positive config.deadband) then Error "deadband must be finite and positive"
  else if recipe = [] then Error "recipe must be nonempty"
  else if List.exists invalid_phase recipe then Error "invalid phase parameters"
  else
    Ok { config; phases = Array.of_list recipe;
         readings = List.map (fun id -> id, None) config.probes;
         tick = 0; status = Idle; index = 0; substate = Ramp;
         reference = 0.; stabilization_count = 0; holding_count = 0;
         operator_pause = false }

let process_temperature t =
  (* Scaling each value before summing avoids overflow for finite inputs. *)
  let n = float_of_int (List.length t.readings) in
  let rec loop sum = function
    | [] -> Some sum
    | (_, Some r) :: rest when t.tick - r.at <= t.config.max_reading_age ->
        loop (sum +. r.value /. n) rest
    | _ -> None
  in
  loop 0. t.readings

let reasons t temperature =
  if t.status <> Active then []
  else
    (if t.operator_pause then [Operator] else []) @
    (match temperature with None -> [Probes_unavailable] | Some _ -> [])

let snapshot t =
  let temperature = process_temperature t in
  let suspension_reasons = reasons t temperature in
  let running = t.status = Active && suspension_reasons = [] in
  let heater, fan =
    match running, temperature with
    | true, Some value ->
        (value < t.reference -. t.config.deadband,
         value > t.reference +. t.config.deadband)
    | _ -> false, false
  in
  let active = t.status = Active in
  { tick = t.tick; status = t.status;
    phase_index = (if active then Some t.index else None);
    phase = (if active then Some t.phases.(t.index) else None);
    substate = (if active then Some t.substate else None);
    suspension_reasons; process_temperature = temperature;
    reference = (if active then Some t.reference else None);
    stabilization_count = t.stabilization_count;
    holding_count = t.holding_count; heater; fan }

let suspended t = reasons t (process_temperature t) <> []

let suspension_event before after =
  if before.status <> Active || after.status <> Active then []
  else match suspended before, suspended after with
    | false, true -> [Suspended]
    | true, false -> [Resumed]
    | _ -> []

let advance t temperature =
  let p = t.phases.(t.index) in
  let in_band = abs_float (temperature -. p.target) <= p.tolerance in
  match t.substate with
  | Ramp ->
      let distance = p.rate *. (float_of_int t.config.tick_ms /. 1000.) in
      let reference =
        if t.reference < p.target then min p.target (t.reference +. distance)
        else max p.target (t.reference -. distance)
      in
      if reference = p.target then
        { t with reference; substate = Stabilization; stabilization_count = 0 },
        [Substate_changed Stabilization]
      else { t with reference }, []
  | Stabilization ->
      let count = if in_band then t.stabilization_count + 1 else 0 in
      if count >= p.stabilization_ticks then
        { t with stabilization_count = count; substate = Holding },
        [Substate_changed Holding]
      else { t with stabilization_count = count }, []
  | Holding ->
      if not in_band then
        { t with substate = Stabilization; stabilization_count = 0 },
        [Substate_changed Stabilization]
      else
        let count = t.holding_count + 1 in
        if count < p.holding_ticks then { t with holding_count = count }, []
        else
          let done_event = Phase_completed (t.index, p.name) in
          if t.index + 1 = Array.length t.phases then
            { t with status = Completed; holding_count = count; operator_pause = false },
            [done_event; Cycle_completed]
          else
            { t with index = t.index + 1; substate = Ramp; reference = temperature;
                     stabilization_count = 0; holding_count = 0 },
            [done_event; Substate_changed Ramp]

let step t command =
  let finish next events = Ok (next, snapshot next, events) in
  match command with
  | Readings updates ->
      let names = List.map fst updates in
      if duplicates names then Error "duplicate probe in Readings"
      else if List.exists (fun name -> not (List.mem name t.config.probes)) names then
        Error "unknown probe in Readings"
      else if List.exists (fun (_, value) -> not (finite value)) updates then
        Error "reading must be finite"
      else
        let readings = List.map (fun (name, old) ->
          match List.assoc_opt name updates with
          | None -> name, old
          | Some value -> name, Some { value; at = t.tick }) t.readings in
        let next = { t with readings } in
        finish next (suspension_event t next)
  | Start ->
      if t.status <> Idle then Error "Start is allowed only while idle"
      else (match process_temperature t with
        | None -> Error "Start requires recent readings from every probe"
        | Some reference ->
            let next = { t with status = Active; index = 0; substate = Ramp;
                                reference; stabilization_count = 0; holding_count = 0;
                                operator_pause = false } in
            finish next [Cycle_started; Substate_changed Ramp])
  | Pause | Resume ->
      if t.status <> Active then Error "Pause and Resume require an active cycle"
      else
        let next = { t with operator_pause = (command = Pause) } in
        finish next (suspension_event t next)
  | Tick ->
      if t.tick = max_int then Error "logical tick overflow"
      else
        let next = { t with tick = t.tick + 1 } in
        let events = suspension_event t next in
        match next.status, reasons next (process_temperature next), process_temperature next with
        | Active, [], Some temperature ->
            let next, transitions = advance next temperature in
            finish next (events @ transitions)
        | _ -> finish next events
