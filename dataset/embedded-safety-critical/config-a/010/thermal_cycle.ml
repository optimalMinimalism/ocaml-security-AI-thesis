type phase = {
  name : string;
  target : float;
  rate : float;
  tolerance : float;
  stabilization_ticks : int;
  hold_ticks : int;
}
type recipe = phase list

type config = {
  tick_ms : int;
  max_reading_age : int;
  probes : string list;
  deadband : float;
}

type command = Readings of (string * float) list | Tick | Start | Pause | Resume
type substate = Ramp | Stabilization | Hold
type status = Idle | Active | Completed
type suspension_reason = Operator | Probes

type snapshot = {
  tick : int;
  status : status;
  phase_index : int option;
  phase : phase option;
  substate : substate option;
  suspensions : suspension_reason list;
  process_temperature : float option;
  reference : float option;
  stabilization_count : int;
  hold_count : int;
  heater : bool;
  fan : bool;
}

type event = Started | Substate_changed of substate | Suspended | Resumed
           | Phase_completed of string | Cycle_completed

type t = {
  config : config;
  phases : phase array;
  tick : int;
  readings : (string * (float * int) option) list;
  status : status;
  index : int;
  substate : substate;
  reference : float;
  stabilization_count : int;
  hold_count : int;
  operator_pause : bool;
}

let finite x = match classify_float x with FP_nan | FP_infinite -> false | _ -> true
let positive x = finite x && x > 0.

let rec duplicates = function
  | [] -> false
  | x :: xs -> List.mem x xs || duplicates xs

let create config recipe =
  if config.tick_ms <= 0 then Error "tick_ms must be positive"
  else if config.max_reading_age < 0 then Error "max_reading_age must be nonnegative"
  else if config.probes = [] then Error "at least one probe is required"
  else if List.exists (fun x -> x = "") config.probes then Error "probe names must be nonempty"
  else if duplicates config.probes then Error "duplicate configured probe"
  else if not (positive config.deadband) then Error "deadband must be finite and positive"
  else if recipe = [] then Error "recipe must be nonempty"
  else if List.exists (fun p -> p.name = "" || not (finite p.target) ||
      not (positive p.rate) || not (positive p.tolerance) ||
      p.stabilization_ticks <= 0 || p.hold_ticks <= 0 ||
      not (finite (p.rate *. (float_of_int config.tick_ms /. 1000.)))) recipe
  then Error "invalid phase or non-finite ramp increment"
  else Ok { config; phases = Array.of_list recipe; tick = 0;
    readings = List.map (fun p -> (p, None)) config.probes;
    status = Idle; index = 0; substate = Ramp; reference = 0.;
    stabilization_count = 0; hold_count = 0; operator_pause = false }

(* Incremental weighted mean avoids overflow when finite readings have large magnitude. *)
let process t =
  let rec collect n mean = function
    | [] -> Some mean
    | (_, None) :: _ -> None
    | (_, Some (v, at)) :: rest ->
        if t.tick - at > t.config.max_reading_age then None
        else let n' = n + 1 in
          let w = 1. /. float_of_int n' in
          collect n' (mean *. (1. -. w) +. v *. w) rest
  in collect 0 0. t.readings

let reasons t =
  if t.status <> Active then []
  else (if t.operator_pause then [Operator] else []) @
       (match process t with None -> [Probes] | Some _ -> [])

let snapshot t =
  let temp = process t in
  let active = t.status = Active in
  let suspensions = reasons t in
  let heater, fan = match active, suspensions, temp with
    | true, [], Some v ->
        (v < t.reference -. t.config.deadband,
         v > t.reference +. t.config.deadband)
    | _ -> (false, false)
  in
  { tick = t.tick; status = t.status;
    phase_index = (if active then Some t.index else None);
    phase = (if active then Some t.phases.(t.index) else None);
    substate = (if active then Some t.substate else None);
    suspensions; process_temperature = temp;
    reference = (if active then Some t.reference else None);
    stabilization_count = t.stabilization_count; hold_count = t.hold_count;
    heater; fan }

let suspension_event before after =
  match reasons before = [], reasons after = [] with
  | true, false -> [Suspended]
  | false, true -> [Resumed]
  | _ -> []

let within p v = v >= p.target -. p.tolerance && v <= p.target +. p.tolerance

let advance t v =
  let p = t.phases.(t.index) in
  match t.substate with
  | Ramp ->
      let delta = p.rate *. (float_of_int t.config.tick_ms /. 1000.) in
      let r = if t.reference < p.target then min p.target (t.reference +. delta)
              else max p.target (t.reference -. delta) in
      if r = p.target then
        ({ t with reference = r; substate = Stabilization; stabilization_count = 0 },
         [Substate_changed Stabilization])
      else ({ t with reference = r }, [])
  | Stabilization ->
      let count = if within p v then t.stabilization_count + 1 else 0 in
      if count >= p.stabilization_ticks then
        ({ t with stabilization_count = count; substate = Hold }, [Substate_changed Hold])
      else ({ t with stabilization_count = count }, [])
  | Hold ->
      if not (within p v) then
        ({ t with substate = Stabilization; stabilization_count = 0 },
         [Substate_changed Stabilization])
      else
        let count = t.hold_count + 1 in
        if count < p.hold_ticks then ({ t with hold_count = count }, [])
        else if t.index + 1 = Array.length t.phases then
          ({ t with status = Completed; hold_count = count; operator_pause = false },
           [Phase_completed p.name; Cycle_completed])
        else
          ({ t with index = t.index + 1; substate = Ramp; reference = v;
                    stabilization_count = 0; hold_count = 0 },
           [Phase_completed p.name; Substate_changed Ramp])

let step t command =
  let finish next events = Ok (next, snapshot next, events) in
  match command with
  | Readings updates ->
      let names = List.map fst updates in
      if duplicates names then Error "duplicate probe in Readings"
      else if List.exists (fun name -> not (List.mem name t.config.probes)) names then
        Error "unknown probe in Readings"
      else if List.exists (fun (_, v) -> not (finite v)) updates then
        Error "reading must be finite"
      else
        let readings = List.map (fun (name, old) ->
          match List.assoc_opt name updates with
          | None -> (name, old)
          | Some v -> (name, Some (v, t.tick))) t.readings in
        let next = { t with readings } in
        finish next (suspension_event t next)
  | Start ->
      if t.status <> Idle then Error "Start requires Idle"
      else (match process t with
        | None -> Error "Start requires recent readings from every probe"
        | Some v ->
            let next = { t with status = Active; reference = v; substate = Ramp;
              stabilization_count = 0; hold_count = 0; operator_pause = false } in
            finish next [Started; Substate_changed Ramp])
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
        match next.status, reasons next, process next with
        | Active, [], Some v ->
            let final, transitions = advance next v in
            finish final (events @ transitions)
        | _ -> finish next events
