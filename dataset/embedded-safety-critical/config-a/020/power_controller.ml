type config = {
  external_qualification_ms : int64;
  transfer_ms : int64;
  minimum : float;
  low : float;
  restore : float;
  charge_start : float;
  charge_end : float;
}

type sample = {
  at_ms : int64;
  external_present : bool;
  battery_percent : float;
}

type event = Start of sample | Stop of sample | Tick of sample

type state = Off | Qualifying_external | External | Transfer_to_battery | Battery | Transfer_to_external

type transition = { source : state; destination : state; at_ms : int64 }

type output = {
  state : state;
  external_connected : bool;
  battery_connected : bool;
  charging : bool;
  primary_loads : bool;
  secondary_loads : bool;
  transitions : transition list;
}

type t = {
  config : config;
  mutable state : state;
  mutable last_at : int64 option;
  mutable phase_since : int64 option;
  mutable qualification_since : int64 option;
  mutable transfer_cancelled : bool;
  mutable secondary_enabled : bool;
  mutable charge_enabled : bool;
}

type creation_result = Accepted of t | Invalid_config of string

let finite x = match classify_float x with FP_nan | FP_infinite -> false | _ -> true

let create c =
  if c.external_qualification_ms <= 0L || c.transfer_ms <= 0L then
    Invalid_config "Durations must be strictly positive"
  else if not (List.for_all finite [c.minimum; c.low; c.restore; c.charge_start; c.charge_end])
       || not (0. <= c.minimum && c.minimum < c.low && c.low < c.restore && c.restore <= 100.)
       || not (0. <= c.charge_start && c.charge_start < c.charge_end && c.charge_end <= 100.) then
    Invalid_config "Invalid percentage thresholds"
  else
    Accepted { config = c; state = Off; last_at = None; phase_since = None;
               qualification_since = None; transfer_cancelled = false;
               secondary_enabled = false; charge_enabled = false }

(* Unsigned subtraction represents the full nonnegative mathematical difference
   between two ordered signed int64 timestamps, even across zero. *)
let expired now since duration =
  Int64.unsigned_compare (Int64.sub now since) duration >= 0

let output t transitions =
  let external_connected = t.state = External in
  let battery_connected = t.state = Battery in
  let powered = external_connected || battery_connected in
  { state = t.state; external_connected; battery_connected;
    charging = external_connected && t.charge_enabled;
    primary_loads = powered; secondary_loads = powered && t.secondary_enabled;
    transitions }

let snapshot t = output t []

let step t event =
  let s = match event with Start s | Stop s | Tick s -> s in
  if not (finite s.battery_percent && 0. <= s.battery_percent && s.battery_percent <= 100.) then
    invalid_arg "battery_percent must be finite and between 0 and 100";
  (match t.last_at with Some previous when s.at_ms < previous -> invalid_arg "timestamps must be nondecreasing" | _ -> ());
  t.last_at <- Some s.at_ms;
  let c = t.config in
  let transitions = ref [] in
  let change destination =
    if destination <> t.state then begin
      transitions := { source = t.state; destination; at_ms = s.at_ms } :: !transitions;
      t.state <- destination;
      t.phase_since <- None;
      t.qualification_since <- None;
      t.transfer_cancelled <- false;
      t.charge_enabled <- false;
      (match destination with
       | Qualifying_external | Transfer_to_battery | Transfer_to_external -> t.phase_since <- Some s.at_ms
       | _ -> ())
    end
  in
  let available = s.battery_percent > c.minimum in
  let update_charge () =
    if s.battery_percent <= c.charge_start then t.charge_enabled <- true
    else if s.battery_percent >= c.charge_end then t.charge_enabled <- false
  in
  (match event with
   | Start _ when t.state = Off -> t.secondary_enabled <- s.battery_percent > c.low
   | _ ->
       if s.battery_percent <= c.low then t.secondary_enabled <- false
       else if s.battery_percent >= c.restore then t.secondary_enabled <- true);
  (match event with
   | Stop _ ->
       change Off;
       t.phase_since <- None;
       t.qualification_since <- None;
       t.transfer_cancelled <- false;
       t.charge_enabled <- false
   | Start _ when t.state = Off ->
       if s.external_present then change Qualifying_external
       else if available then change Battery
   | Start _ | Tick _ ->
       match t.state with
       | Off -> ()
       | Qualifying_external ->
           if not s.external_present then change (if available then Battery else Off)
           else (match t.phase_since with
             | Some since when expired s.at_ms since c.external_qualification_ms -> change External
             | _ -> ())
       | External ->
           if not s.external_present then change Transfer_to_battery
       | Transfer_to_battery ->
           (match t.phase_since with
            | Some since when expired s.at_ms since c.transfer_ms -> change (if available then Battery else Off)
            | _ -> ())
       | Battery ->
           if not available then change Off
           else if not s.external_present then t.qualification_since <- None
           else (match t.qualification_since with
             | None -> t.qualification_since <- Some s.at_ms
             | Some since when expired s.at_ms since c.external_qualification_ms -> change Transfer_to_external
             | Some _ -> ())
       | Transfer_to_external ->
           if not s.external_present then t.transfer_cancelled <- true;
           (match t.phase_since with
            | Some since when expired s.at_ms since c.transfer_ms ->
                if t.transfer_cancelled then change (if available then Battery else Off)
                else change External
            | _ -> ()));
  if t.state = External then update_charge ();
  output t (List.rev !transitions)
