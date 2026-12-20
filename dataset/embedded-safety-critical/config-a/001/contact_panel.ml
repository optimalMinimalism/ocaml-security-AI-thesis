module Contacts = Map.Make (String)

type config = {
  id : string;
  initial_level : bool;
  debounce_ms : int64;
}

type command =
  | Sample of { at_ms : int64; id : string; level : bool }
  | Advance of { at_ms : int64 }

type event = {
  id : string;
  level : bool;
  confirmed_at_ms : int64;
}

type pending_change = {
  level : bool;
  since_ms : int64;
}

type contact_snapshot = {
  id : string;
  debounce_ms : int64;
  confirmed_level : bool;
  observed_level : bool;
  pending : pending_change option;
}

type snapshot = {
  at_ms : int64;
  contacts : contact_snapshot list;
}

type contact = {
  config : config;
  confirmed : bool;
  observed : bool;
  pending : pending_change option;
}

type t = {
  now_ms : int64;
  by_id : contact Contacts.t;
}

let create (configs : config list) : (t, string) result =
  let rec build by_id = function
    | [] -> Ok { now_ms = 0L; by_id }
    | (config : config) :: rest ->
        if Int64.compare config.debounce_ms 0L <= 0 then
          Error
            (Printf.sprintf
               "Durata di consolidamento non positiva per il contatto %S"
               config.id)
        else if Contacts.mem config.id by_id then
          Error (Printf.sprintf "Identificatore duplicato: %S" config.id)
        else
          let contact = {
            config;
            confirmed = config.initial_level;
            observed = config.initial_level;
            pending = None;
          } in
          build (Contacts.add config.id contact by_id) rest
  in
  build Contacts.empty configs

let compare_events (a : event) (b : event) =
  let by_time = Int64.compare a.confirmed_at_ms b.confirmed_at_ms in
  if by_time <> 0 then by_time else String.compare a.id b.id

let confirm_due now_ms by_id =
  let by_id, events =
    Contacts.fold
      (fun id (contact : contact) (updated, events) ->
        match contact.pending with
        | Some pending
          when Int64.compare
                 (Int64.sub now_ms pending.since_ms)
                 contact.config.debounce_ms >= 0 ->
            (* Gli operandi della sottrazione sono non negativi e ordinati.
               La somma seguente è <= now_ms, quindi è rappresentabile. *)
            let event = {
              id;
              level = pending.level;
              confirmed_at_ms =
                Int64.add pending.since_ms contact.config.debounce_ms;
            } in
            let contact = {
              contact with confirmed = pending.level; pending = None
            } in
            Contacts.add id contact updated, event :: events
        | _ -> Contacts.add id contact updated, events)
      by_id (Contacts.empty, [])
  in
  by_id, List.sort compare_events events

let step (state : t) (command : command)
    : (t * event list, string) result =
  let at_ms =
    match command with
    | Sample { at_ms; _ } | Advance { at_ms } -> at_ms
  in
  if Int64.compare at_ms 0L < 0 then
    Error (Printf.sprintf "Istante negativo: %Ld" at_ms)
  else if Int64.compare at_ms state.now_ms < 0 then
    Error
      (Printf.sprintf "Tempo regressivo: %Ld precede %Ld"
         at_ms state.now_ms)
  else
    let validation =
      match command with
      | Sample { id; _ } when not (Contacts.mem id state.by_id) ->
          Error (Printf.sprintf "Identificatore sconosciuto: %S" id)
      | _ -> Ok ()
    in
    match validation with
    | Error message -> Error message
    | Ok () ->
        let by_id, events = confirm_due at_ms state.by_id in
        let by_id =
          match command with
          | Advance _ -> by_id
          | Sample { id; level; _ } ->
              Contacts.update id
                (function
                  | None -> None
                  | Some contact ->
                      if level = contact.observed then Some contact
                      else
                        let pending =
                          if level = contact.confirmed then None
                          else Some { level; since_ms = at_ms }
                        in
                        Some { contact with observed = level; pending })
                by_id
        in
        Ok ({ now_ms = at_ms; by_id }, events)

let snapshot (state : t) : snapshot =
  let contacts =
    Contacts.bindings state.by_id
    |> List.map (fun (id, (contact : contact)) ->
           ({
             id;
             debounce_ms = contact.config.debounce_ms;
             confirmed_level = contact.confirmed;
             observed_level = contact.observed;
             pending = contact.pending;
           } : contact_snapshot))
  in
  { at_ms = state.now_ms; contacts }
