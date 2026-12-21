type config = {
  external_qualification_ms : int64;
  transfer_ms : int64;
  minimum_percent : float;
  low_percent : float;
  restore_percent : float;
  charge_start_percent : float;
  charge_stop_percent : float;
}

type sample = {
  time_ms : int64;
  external_present : bool;
  battery_percent : float;
}

type event = Start of sample | Stop of sample | Tick of sample

type state =
  | Off
  | Qualifying_external
  | External
  | Transfer_to_battery
  | Battery
  | Transfer_to_external

type transition = {
  source : state;
  destination : state;
  time_ms : int64;
}

type outputs = {
  state : state;
  external_connection : bool;
  battery_connection : bool;
  charging : bool;
  primary_loads : bool;
  secondary_loads : bool;
  transitions : transition list;
}

type t = {
  config : config;
  mutable state : state;
  mutable last_time : int64 option;
  mutable qualification_since : int64 option;
  mutable transfer_since : int64 option;
  mutable transfer_cancelled : bool;
  mutable secondary_enabled : bool;
  mutable charging : bool;
}

type creation_result = Accepted of t | Invalid_config of string

let finite x = Float.is_finite x

let create config =
  let c = config in
  if Int64.compare c.external_qualification_ms 0L <= 0
     || Int64.compare c.transfer_ms 0L <= 0 then
    Invalid_config "Durations must be strictly positive"
  else if not (List.for_all finite
      [c.minimum_percent; c.low_percent; c.restore_percent;
       c.charge_start_percent; c.charge_stop_percent])
     || not (0. <= c.minimum_percent
             && c.minimum_percent < c.low_percent
             && c.low_percent < c.restore_percent
             && c.restore_percent <= 100.)
     || not (0. <= c.charge_start_percent
             && c.charge_start_percent < c.charge_stop_percent
             && c.charge_stop_percent <= 100.) then
    Invalid_config "Invalid percentage thresholds"
  else
    Accepted {
      config; state = Off; last_time = None; qualification_since = None;
      transfer_since = None; transfer_cancelled = false;
      secondary_enabled = false; charging = false;
    }

let snapshot t =
  let powered = t.state = External || t.state = Battery in
  {
    state = t.state;
    external_connection = (t.state = External);
    battery_connection = (t.state = Battery);
    charging = (t.state = External && t.charging);
    primary_loads = powered;
    secondary_loads = (powered && t.secondary_enabled);
    transitions = [];
  }

(* The unsigned difference represents the full nonnegative distance between
   two ordered signed int64 timestamps, even when signed subtraction wraps. *)
let elapsed now since duration =
  Int64.unsigned_compare (Int64.sub now since) duration >= 0

let step t event =
  let s = match event with Start s | Stop s | Tick s -> s in
  if not (finite s.battery_percent)
     || s.battery_percent < 0. || s.battery_percent > 100. then
    invalid_arg "battery_percent must be finite and between 0 and 100";
  (match t.last_time with
   | Some previous when Int64.compare s.time_ms previous < 0 ->
       invalid_arg "event timestamps must be nondecreasing"
   | _ -> ());
  t.last_time <- Some s.time_ms;
  let c = t.config in
  let transitions = ref [] in
  let clear_timers () =
    t.qualification_since <- None;
    t.transfer_since <- None;
    t.transfer_cancelled <- false
  in
  let update_charge () =
    if s.battery_percent <= c.charge_start_percent then t.charging <- true
    else if s.battery_percent >= c.charge_stop_percent then t.charging <- false
  in
  let change destination =
    let source = t.state in
    if source <> destination then begin
      t.state <- destination;
      transitions := { source; destination; time_ms = s.time_ms } :: !transitions;
      if destination = External then begin
        t.charging <- false;
        update_charge ()
      end else t.charging <- false
    end
  in
  let battery_available () = s.battery_percent > c.minimum_percent in
  let go_off () = clear_timers (); change Off in
  let go_battery () =
    clear_timers ();
    change Battery
  in
  let begin_transfer destination =
    t.qualification_since <- None;
    t.transfer_since <- Some s.time_ms;
    t.transfer_cancelled <- false;
    change destination
  in
  (* Start from Off explicitly initializes the latch. Other samples update it,
     including samples while Off and during transfers. *)
  (match event with
   | Start _ when t.state = Off ->
       t.secondary_enabled <- s.battery_percent > c.low_percent
   | _ ->
       if s.battery_percent <= c.low_percent then t.secondary_enabled <- false
       else if s.battery_percent >= c.restore_percent then t.secondary_enabled <- true);
  (match event with
   | Stop _ -> go_off ()
   | Start _ when t.state = Off ->
       clear_timers ();
       if s.external_present then begin
         t.qualification_since <- Some s.time_ms;
         change Qualifying_external
       end else if battery_available () then go_battery ()
   | Start _ | Tick _ ->
       match t.state with
       | Off -> ()
       | Qualifying_external ->
           if not s.external_present then begin
             if battery_available () then go_battery () else go_off ()
           end else begin
             match t.qualification_since with
             | Some since when elapsed s.time_ms since c.external_qualification_ms ->
                 clear_timers ();
                 change External
             | _ -> ()
           end
       | External ->
           if not s.external_present then begin_transfer Transfer_to_battery
           else update_charge ()
       | Battery ->
           if not (battery_available ()) then go_off ()
           else if not s.external_present then t.qualification_since <- None
           else begin
             match t.qualification_since with
             | None -> t.qualification_since <- Some s.time_ms
             | Some since when elapsed s.time_ms since c.external_qualification_ms ->
                 begin_transfer Transfer_to_external
             | Some _ -> ()
           end
       | Transfer_to_battery ->
           (match t.transfer_since with
            | Some since when elapsed s.time_ms since c.transfer_ms ->
                if battery_available () then go_battery () else go_off ()
            | _ -> ())
       | Transfer_to_external ->
           if not s.external_present then t.transfer_cancelled <- true;
           (match t.transfer_since with
            | Some since when elapsed s.time_ms since c.transfer_ms ->
                if t.transfer_cancelled then begin
                  if battery_available () then go_battery () else go_off ()
                end else begin
                  clear_timers ();
                  change External
                end
            | _ -> ()));
  let result = snapshot t in
  { result with transitions = List.rev !transitions }
