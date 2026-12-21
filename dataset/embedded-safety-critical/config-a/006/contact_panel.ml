type config = {
  id : string;
  initial_level : bool;
  debounce_ms : int64;
}

type command =
  | Sample of { time : int64; id : string; level : bool }
  | Advance of { time : int64 }

type event = {
  id : string;
  level : bool;
  time : int64;
}

type pending = {
  level : bool;
  since : int64;
  deadline : int64 option;
}

type contact_snapshot = {
  id : string;
  confirmed_level : bool;
  observed_level : bool;
  pending : pending option;
}

module Contacts = Map.Make (String)

type contact = {
  duration : int64;
  confirmed : bool;
  observed : bool;
  pending : pending option;
}

type t = {
  time : int64;
  contacts : contact Contacts.t;
}

let create configs =
  let rec add contacts = function
    | [] -> Ok { time = 0L; contacts }
    | (config : config) :: rest ->
        if String.equal config.id "" then
          Error "Contact identifier must not be empty"
        else if Int64.compare config.debounce_ms 0L <= 0 then
          Error (Printf.sprintf "Contact %S has a nonpositive duration" config.id)
        else if Contacts.mem config.id contacts then
          Error (Printf.sprintf "Duplicate contact identifier %S" config.id)
        else
          let contact = {
            duration = config.debounce_ms;
            confirmed = config.initial_level;
            observed = config.initial_level;
            pending = None;
          } in
          add (Contacts.add config.id contact contacts) rest
  in
  add Contacts.empty configs

let deadline time duration =
  if Int64.compare time (Int64.sub Int64.max_int duration) > 0 then None
  else Some (Int64.add time duration)

let event_compare (a : event) (b : event) =
  let c = Int64.compare a.time b.time in
  if c <> 0 then c else String.compare a.id b.id

let step state command =
  let time = match command with Sample s -> s.time | Advance a -> a.time in
  if Int64.compare time 0L < 0 then Error "Time must be nonnegative"
  else if Int64.compare time state.time < 0 then Error "Time must not go backwards"
  else
    match command with
    | Sample { id; _ } when not (Contacts.mem id state.contacts) ->
        Error (Printf.sprintf "Unknown contact identifier %S" id)
    | _ ->
        let events = ref [] in
        let contacts = Contacts.mapi (fun id contact ->
          match contact.pending with
          | Some { level; deadline = Some due; _ } when Int64.compare due time <= 0 ->
              events := { id; level; time = due } :: !events;
              { contact with confirmed = level; pending = None }
          | _ -> contact
        ) state.contacts in
        let contacts = match command with
          | Advance _ -> contacts
          | Sample { id; level; _ } ->
              let contact = Contacts.find id contacts in
              let contact =
                if Bool.equal level contact.observed then contact
                else if Bool.equal level contact.confirmed then
                  { contact with observed = level; pending = None }
                else
                  { contact with observed = level;
                    pending = Some { level; since = time;
                                     deadline = deadline time contact.duration } }
              in
              Contacts.add id contact contacts
        in
        Ok ({ time; contacts }, List.sort event_compare !events)

let snapshot state =
  Contacts.bindings state.contacts
  |> List.map (fun (id, contact) ->
      { id; confirmed_level = contact.confirmed;
        observed_level = contact.observed; pending = contact.pending })
