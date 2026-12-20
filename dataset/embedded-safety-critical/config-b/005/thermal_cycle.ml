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
  enabled_probes : string list;
  deadband : float;
}

type command = Readings of (string * float) list | Tick | Start | Pause | Resume

type lifecycle = Inactive | Active | Completed

type substate = Ramp | Stabilization | Holding

type suspension_reason = Operator | Probes

type probe_snapshot = {
  probe : string;
  value : float option;
  last_tick : int option;
  recent : bool;
}

type snapshot = {
  tick : int;
  lifecycle : lifecycle;
  phase_index : int option;
  phase : phase option;
  substate : substate option;
  suspension_reasons : suspension_reason list;
  probes : probe_snapshot list;
  process_temperature : float option;
  reference : float option;
  stabilization_count : int;
  holding_count : int;
  heater : bool;
  fan : bool;
}

type event =
  | Started
  | Substate_changed of {
      phase_index : int;
      previous : substate option;
      current : substate option;
    }
  | Suspended of suspension_reason list
  | Resumed
  | Phase_completed of int * string
  | Cycle_completed

type t = {
  config : config;
  recipe : phase array;
  now : int;
  samples : (string * (float * int) option) list;
  life : lifecycle;
  index : int option;
  mode : substate option;
  operator_paused : bool;
  reference_value : float option;
  stable : int;
  held : int;
}

let finite x = match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let positive x = finite x && x > 0.

let rec duplicate = function
  | [] -> None
  | x :: xs -> if List.mem x xs then Some x else duplicate xs

let create config recipe =
  if config.tick_ms <= 0 then Error "tick_ms deve essere positivo"
  else if config.max_reading_age < 0 then Error "max_reading_age deve essere non negativo"
  else if not (positive config.deadband) then Error "deadband deve essere finita e positiva"
  else if config.enabled_probes = [] then Error "Serve almeno una sonda abilitata"
  else match duplicate config.enabled_probes with
  | Some id -> Error ("Sonda duplicata nella configurazione: " ^ id)
  | None ->
      if recipe = [] then Error "La ricetta deve contenere almeno una fase"
      else
        let rec validate i = function
          | [] -> Ok ()
          | p :: ps ->
              if not (finite p.target && positive p.rate && positive p.tolerance)
                 || p.stabilization_ticks <= 0 || p.holding_ticks <= 0
              then Error (Printf.sprintf "Parametri non validi nella fase %d (%s)" i p.name)
              else validate (i + 1) ps
        in
        match validate 0 recipe with
        | Error e -> Error e
        | Ok () -> Ok {
            config; recipe = Array.of_list recipe; now = 0;
            samples = List.map (fun id -> id, None) config.enabled_probes;
            life = Inactive; index = None; mode = None;
            operator_paused = false; reference_value = None; stable = 0; held = 0;
          }

let recent t = function
  | None -> false
  | Some (_, stamp) -> t.now - stamp <= t.config.max_reading_age

(* Scaling prevents overflow when averaging finite values near max_float. *)
let mean values =
  let scale = List.fold_left (fun acc x -> max acc (abs_float x)) 0. values in
  if scale = 0. then 0.
  else
    let n = float_of_int (List.length values) in
    let normalized = List.fold_left (fun acc x -> acc +. (x /. scale) /. n) 0. values in
    max (-1.) (min 1. normalized) *. scale

let process t =
  if List.for_all (fun (_, sample) -> recent t sample) t.samples then
    Some (mean (List.map (function _, Some (v, _) -> v | _ -> assert false) t.samples))
  else None

let reasons t =
  if t.life <> Active then []
  else
    (if t.operator_paused then [Operator] else []) @
    (if process t = None then [Probes] else [])

let snapshot t =
  let temperature = process t in
  let suspension_reasons = reasons t in
  let heater, fan =
    match t.life, suspension_reasons, temperature, t.reference_value with
    | Active, [], Some p, Some r ->
        (p < r && r -. p > t.config.deadband),
        (p > r && p -. r > t.config.deadband)
    | _ -> false, false
  in
  {
    tick = t.now; lifecycle = t.life; phase_index = t.index;
    phase = Option.map (Array.get t.recipe) t.index;
    substate = t.mode; suspension_reasons;
    probes = List.map (fun (probe, sample) -> {
      probe;
      value = Option.map fst sample;
      last_tick = Option.map snd sample;
      recent = recent t sample;
    }) t.samples;
    process_temperature = temperature;
    reference = t.reference_value;
    stabilization_count = t.stable; holding_count = t.held;
    heater; fan;
  }

let change index previous current =
  Substate_changed { phase_index = index; previous; current }

let advance t =
  match t.index, t.mode, t.reference_value, process t with
  | Some i, Some mode, Some reference, Some temperature ->
      let phase = t.recipe.(i) in
      let in_band = abs_float (temperature -. phase.target) <= phase.tolerance in
      begin match mode with
      | Ramp ->
          let delta = phase.rate *. (float_of_int t.config.tick_ms /. 1000.) in
          let next =
            if reference < phase.target then min phase.target (reference +. delta)
            else if reference > phase.target then max phase.target (reference -. delta)
            else phase.target
          in
          if next = phase.target then
            { t with reference_value = Some next; mode = Some Stabilization; stable = 0 },
            [change i (Some Ramp) (Some Stabilization)]
          else { t with reference_value = Some next }, []
      | Stabilization ->
          let stable = if in_band then t.stable + 1 else 0 in
          if stable >= phase.stabilization_ticks then
            { t with stable; mode = Some Holding },
            [change i (Some Stabilization) (Some Holding)]
          else { t with stable }, []
      | Holding ->
          if not in_band then
            { t with mode = Some Stabilization; stable = 0 },
            [change i (Some Holding) (Some Stabilization)]
          else
            let held = t.held + 1 in
            if held < phase.holding_ticks then { t with held }, []
            else
              let events = [Phase_completed (i, phase.name); change i (Some Holding) None] in
              if i + 1 < Array.length t.recipe then
                { t with index = Some (i + 1); mode = Some Ramp;
                         reference_value = Some temperature; stable = 0; held = 0 },
                events @ [change (i + 1) None (Some Ramp)]
              else
                { t with life = Completed; mode = None; held },
                events @ [Cycle_completed]
      end
  | _ -> t, []

let validate_readings t readings =
  let rec loop seen = function
    | [] -> Ok ()
    | (id, value) :: rest ->
        if not (List.mem_assoc id t.samples) then Error ("Sonda sconosciuta: " ^ id)
        else if List.mem id seen then Error ("Sonda duplicata nel comando: " ^ id)
        else if not (finite value) then Error ("Lettura non finita: " ^ id)
        else loop (id :: seen) rest
  in
  loop [] readings

let raw_step t = function
  | Readings updates ->
      begin match validate_readings t updates with
      | Error e -> Error e
      | Ok () ->
          let samples = List.map (fun (id, old) ->
            match List.assoc_opt id updates with
            | None -> id, old
            | Some value -> id, Some (value, t.now)) t.samples
          in
          Ok ({ t with samples }, [])
      end
  | Start ->
      if t.life <> Inactive then Error "Start ammesso soltanto in Inactive"
      else begin match process t with
      | None -> Error "Start richiede letture recenti di tutte le sonde"
      | Some temperature ->
          Ok ({ t with life = Active; index = Some 0; mode = Some Ramp;
                       reference_value = Some temperature; stable = 0; held = 0 },
              [Started; change 0 None (Some Ramp)])
      end
  | Pause ->
      if t.life <> Active then Error "Pause ammesso soltanto durante il ciclo attivo"
      else Ok ({ t with operator_paused = true }, [])
  | Resume ->
      if t.life <> Active then Error "Resume ammesso soltanto durante il ciclo attivo"
      else Ok ({ t with operator_paused = false }, [])
  | Tick ->
      if t.now = max_int then Error "Overflow del tempo logico"
      else
        let next = { t with now = t.now + 1 } in
        if next.life = Active && reasons next = [] then Ok (advance next)
        else Ok (next, [])

let step t command =
  let was_suspended = reasons t <> [] in
  match raw_step t command with
  | Error e -> Error e
  | Ok (next, events) ->
      let next_reasons = reasons next in
      let suspension_events =
        match was_suspended, next_reasons <> [] with
        | false, true -> [Suspended next_reasons]
        | true, false -> [Resumed]
        | _ -> []
      in
      Ok (next, snapshot next, events @ suspension_events)
