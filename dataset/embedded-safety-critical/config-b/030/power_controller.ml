type config = {
  external_qualification_ms : int64;
  transfer_ms : int64;
  minimum_percent : float;
  low_percent : float;
  recovery_percent : float;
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

type command = Start | Stop | Tick

type event = {
  command : command;
  at_ms : int64;
  external_present : bool;
  battery_percent : float;
}

type transition = {
  from_state : state;
  to_state : state;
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

type input_error =
  | Invalid_battery_percent of float
  | Decreasing_timestamp of { previous_ms : int64; received_ms : int64 }

(* I temporizzatori appartengono alla fase che li ha avviati.
   Il booleano di Returning indica una cancellazione irreversibile. *)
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
  last_ms : int64 option;
  secondary_enabled : bool;
  charge_enabled : bool;
  last_output : output;
}

let state_of_mode = function
  | Disabled -> Off
  | Qualifying _ -> Qualifying_external
  | On_external -> External
  | To_battery _ -> Transfer_to_battery
  | On_battery _ -> Battery
  | Returning _ -> Transfer_to_external

let string_of_state = function
  | Off -> "Off"
  | Qualifying_external -> "Qualifying_external"
  | External -> "External"
  | Transfer_to_battery -> "Transfer_to_battery"
  | Battery -> "Battery"
  | Transfer_to_external -> "Transfer_to_external"

let finite x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let percentage x = finite x && x >= 0. && x <= 100.

let initial_output = {
  state = Off;
  external_connected = false;
  battery_connected = false;
  charging = false;
  primary_loads = false;
  secondary_loads = false;
  transitions = [];
}

let create config =
  let errors = ref [] in
  let require condition message =
    if not condition then errors := message :: !errors
  in
  require (Int64.compare config.external_qualification_ms 0L > 0)
    "external_qualification_ms deve essere strettamente positiva";
  require (Int64.compare config.transfer_ms 0L > 0)
    "transfer_ms deve essere strettamente positiva";
  require
    (percentage config.minimum_percent
     && percentage config.low_percent
     && percentage config.recovery_percent
     && config.minimum_percent < config.low_percent
     && config.low_percent < config.recovery_percent)
    "Soglie richieste: 0 <= minimo < bassa < ripristino <= 100, finite";
  require
    (percentage config.charge_start_percent
     && percentage config.charge_end_percent
     && config.charge_start_percent < config.charge_end_percent)
    "Soglie richieste: 0 <= avvio_ricarica < fine_ricarica <= 100, finite";
  match List.rev !errors with
  | [] ->
      Ok {
        config;
        mode = Disabled;
        last_ms = None;
        secondary_enabled = false;
        charge_enabled = false;
        last_output = initial_output;
      }
  | errors -> Error errors

let snapshot t = t.last_output

(* Gli istanti sono ordinati con confronto signed. La differenza matematica
   puo' pero' arrivare a 2^64-1: la sottrazione modulare e il confronto unsigned
   evitano overflow anche attraversando lo zero o fra gli estremi int64. *)
let expired ~now ~since ~duration =
  Int64.unsigned_compare (Int64.sub now since) duration >= 0

let next_mode t (event : event) =
  let c = t.config in
  let now = event.at_ms in
  let available = event.battery_percent > c.minimum_percent in
  let battery_or_off () =
    if available then On_battery None else Disabled
  in
  if event.command = Stop then Disabled
  else
    match t.mode with
    | Disabled ->
        if event.command <> Start then Disabled
        else if event.external_present then Qualifying now
        else battery_or_off ()
    | Qualifying since ->
        if not event.external_present then battery_or_off ()
        else if expired ~now ~since ~duration:c.external_qualification_ms
        then On_external
        else t.mode
    | On_external ->
        if event.external_present then On_external else To_battery now
    | To_battery since ->
        if expired ~now ~since ~duration:c.transfer_ms
        then battery_or_off ()
        else t.mode
    | On_battery qualification ->
        if not available then Disabled
        else if not event.external_present then On_battery None
        else (
          match qualification with
          | None -> On_battery (Some now)
          | Some since ->
              if expired ~now ~since ~duration:c.external_qualification_ms
              then Returning (now, false)
              else t.mode)
    | Returning (since, cancelled) ->
        let cancelled = cancelled || not event.external_present in
        if expired ~now ~since ~duration:c.transfer_ms then
          if cancelled then battery_or_off () else On_external
        else Returning (since, cancelled)

let update_secondary c previous level =
  if level <= c.low_percent then false
  else if level >= c.recovery_percent then true
  else previous

let update_charge c previous level =
  if level <= c.charge_start_percent then true
  else if level >= c.charge_end_percent then false
  else previous

let apply_event t (event : event) =
  let previous_state = state_of_mode t.mode in
  let mode = next_mode t event in
  let state = state_of_mode mode in
  let secondary_enabled =
    if previous_state = Off && event.command = Start then
      event.battery_percent > t.config.low_percent
    else
      update_secondary t.config t.secondary_enabled event.battery_percent
  in
  let charge_enabled =
    if state = External then
      update_charge t.config
        (previous_state = External && t.charge_enabled)
        event.battery_percent
    else false
  in
  let transitions =
    if previous_state = state then []
    else [{ from_state = previous_state; to_state = state;
            at_ms = event.at_ms }]
  in
  let powered = state = External || state = Battery in
  let output = {
    state;
    external_connected = state = External;
    battery_connected = state = Battery;
    charging = charge_enabled;
    primary_loads = powered;
    secondary_loads = powered && secondary_enabled;
    transitions;
  } in
  let next = {
    config = t.config;
    mode;
    last_ms = Some event.at_ms;
    secondary_enabled;
    charge_enabled;
    last_output = output;
  } in
  Ok (next, output)

let step t (event : event) =
  if not (percentage event.battery_percent) then
    Error (Invalid_battery_percent event.battery_percent)
  else
    match t.last_ms with
    | Some previous_ms when Int64.compare event.at_ms previous_ms < 0 ->
        Error (Decreasing_timestamp { previous_ms; received_ms = event.at_ms })
    | None | Some _ -> apply_event t event
