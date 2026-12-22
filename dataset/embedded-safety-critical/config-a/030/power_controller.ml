type config = {
  external_qualification_ms : int64;
  transfer_ms : int64;
  minimum_percent : float;
  low_percent : float;
  restore_percent : float;
  charge_start_percent : float;
  charge_end_percent : float;
}

type state =
  | Off
  | Qualifying_external
  | External
  | Transfer_to_battery
  | Battery
  | Transfer_to_external

type sample = {
  at_ms : int64;
  external_present : bool;
  battery_percent : float;
}

type event = Start of sample | Stop of sample | Tick of sample

type transition = {
  source : state;
  destination : state;
  at_ms : int64;
}

type output = {
  state : state;
  external_connected : bool;
  battery_connected : bool;
  charging : bool;
  primary_loads : bool;
  secondary_loads : bool;
  transitions : transition list;
}

type config_error =
  | Invalid_external_qualification_duration
  | Invalid_transfer_duration
  | Invalid_battery_thresholds
  | Invalid_charge_thresholds

(* Le varianti interne rendono espliciti i temporizzatori di ogni fase.
   Il booleano di Returning indica un annullamento irrevocabile. *)
type mode =
  | Disabled
  | Qualifying of int64
  | On_external
  | To_battery of int64
  | On_battery of int64 option
  | Returning of int64 * bool

type t = {
  config : config;
  mode : mode;
  last_at_ms : int64 option;
  secondary_enabled : bool;
  charge_enabled : bool;
}

let finite x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let percent x = finite x && x >= 0. && x <= 100.

let create config =
  let errors =
    List.filter_map (fun (valid, error) -> if valid then None else Some error)
      [
        (config.external_qualification_ms > 0L,
         Invalid_external_qualification_duration);
        (config.transfer_ms > 0L, Invalid_transfer_duration);
        (percent config.minimum_percent && percent config.low_percent
         && percent config.restore_percent
         && config.minimum_percent < config.low_percent
         && config.low_percent < config.restore_percent,
         Invalid_battery_thresholds);
        (percent config.charge_start_percent && percent config.charge_end_percent
         && config.charge_start_percent < config.charge_end_percent,
         Invalid_charge_thresholds);
      ]
  in
  match errors with
  | _ :: _ -> Error errors
  | [] ->
      Ok { config; mode = Disabled; last_at_ms = None;
           secondary_enabled = false; charge_enabled = false }

let state_of_mode = function
  | Disabled -> Off
  | Qualifying _ -> Qualifying_external
  | On_external -> External
  | To_battery _ -> Transfer_to_battery
  | On_battery _ -> Battery
  | Returning _ -> Transfer_to_external

let snapshot t =
  let external_connected = t.mode = On_external in
  let battery_connected =
    match t.mode with On_battery _ -> true | _ -> false
  in
  let powered = external_connected || battery_connected in
  {
    state = state_of_mode t.mode;
    external_connected;
    battery_connected;
    charging = external_connected && t.charge_enabled;
    primary_loads = powered;
    secondary_loads = powered && t.secondary_enabled;
    transitions = [];
  }

(* now >= since. Una differenza negativa indica un intervallo matematico
   maggiore di Int64.max_int, quindi maggiore di ogni durata ammessa.
   Non si sommano scadenze agli istanti, evitando overflow alla frontiera. *)
let expired ~now ~since ~duration =
  let elapsed = Int64.sub now since in
  elapsed < 0L || elapsed >= duration

let sample_of_event = function Start s | Stop s | Tick s -> s

let update_secondary config previous level =
  if level <= config.low_percent then false
  else if level >= config.restore_percent then true
  else previous

let update_charge config previous level =
  if level <= config.charge_start_percent then true
  else if level >= config.charge_end_percent then false
  else previous

let step t event =
  let s = sample_of_event event in
  if not (percent s.battery_percent) then
    invalid_arg "Power_controller.step: invalid battery percentage";
  (match t.last_at_ms with
   | Some previous when s.at_ms < previous ->
       invalid_arg "Power_controller.step: decreasing timestamp"
   | _ -> ());
  let config = t.config in
  let available = s.battery_percent > config.minimum_percent in
  let battery_mode () =
    if available then
      On_battery (if s.external_present then Some s.at_ms else None)
    else Disabled
  in
  let secondary_enabled =
    match event, t.mode with
    | Start _, Disabled -> s.battery_percent > config.low_percent
    | _ -> update_secondary config t.secondary_enabled s.battery_percent
  in
  let mode =
    match event with
    | Stop _ -> Disabled
    | Start _ when t.mode = Disabled ->
        if s.external_present then Qualifying s.at_ms else battery_mode ()
    | Start _ | Tick _ ->
        match t.mode with
        | Disabled -> Disabled
        | Qualifying since ->
            if not s.external_present then battery_mode ()
            else if expired ~now:s.at_ms ~since
                ~duration:config.external_qualification_ms then On_external
            else t.mode
        | On_external ->
            if s.external_present then On_external else To_battery s.at_ms
        | To_battery since ->
            if expired ~now:s.at_ms ~since ~duration:config.transfer_ms
            then battery_mode ()
            else t.mode
        | On_battery qualification ->
            if not available then Disabled
            else if not s.external_present then On_battery None
            else
              (match qualification with
               | None -> On_battery (Some s.at_ms)
               | Some since ->
                   if expired ~now:s.at_ms ~since
                       ~duration:config.external_qualification_ms
                   then Returning (s.at_ms, false)
                   else t.mode)
        | Returning (since, cancelled) ->
            let cancelled = cancelled || not s.external_present in
            if expired ~now:s.at_ms ~since ~duration:config.transfer_ms then
              if cancelled then battery_mode () else On_external
            else Returning (since, cancelled)
  in
  let charge_enabled =
    match mode with
    | On_external ->
        let previous =
          match t.mode with On_external -> t.charge_enabled | _ -> false
        in
        update_charge config previous s.battery_percent
    | _ -> false
  in
  let next =
    { config; mode; last_at_ms = Some s.at_ms;
      secondary_enabled; charge_enabled }
  in
  let source = state_of_mode t.mode in
  let destination = state_of_mode mode in
  let transitions =
    if source = destination then []
    else [{ source; destination; at_ms = s.at_ms }]
  in
  let output = snapshot next in
  next, { output with transitions }
