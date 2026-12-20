module Id_map = Map.Make (String)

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
  at_ms : int64;
}

type pending = {
  level : bool;
  since_ms : int64;
  due_ms : int64 option;
}

type contact_snapshot = {
  id : string;
  confirmed_level : bool;
  observed_level : bool;
  pending : pending option;
}

type snapshot = {
  at_ms : int64;
  contacts : contact_snapshot list;
}

type contact = {
  duration_ms : int64;
  confirmed : bool;
  observed : bool;
  candidate : pending option;
}

type t = {
  now_ms : int64;
  by_id : contact Id_map.t;
}

let create configs =
  let rec build by_id = function
    | [] -> Ok { now_ms = 0L; by_id }
    | (c : config) :: rest ->
        if Id_map.mem c.id by_id then
          Error (Printf.sprintf "Identificatore duplicato: %S" c.id)
        else if Int64.compare c.debounce_ms 0L <= 0 then
          Error
            (Printf.sprintf
               "Durata di consolidamento non positiva per %S: %Ld ms"
               c.id c.debounce_ms)
        else
          let contact = {
            duration_ms = c.debounce_ms;
            confirmed = c.initial_level;
            observed = c.initial_level;
            candidate = None;
          } in
          build (Id_map.add c.id contact by_id) rest
  in
  build Id_map.empty configs

let deadline since duration =
  if Int64.compare since (Int64.sub Int64.max_int duration) > 0 then
    None
  else
    Some (Int64.add since duration)

let compare_events (a : event) (b : event) =
  let order = Int64.compare a.at_ms b.at_ms in
  if order <> 0 then order else String.compare a.id b.id

let settle by_id at_ms =
  let updated, events =
    Id_map.fold
      (fun id contact (updated, events) ->
        match contact.candidate with
        | Some { level; due_ms = Some due; _ }
          when Int64.compare due at_ms <= 0 ->
            let contact = {
              contact with confirmed = level; candidate = None
            } in
            let event : event = { id; level; at_ms = due } in
            (Id_map.add id contact updated, event :: events)
        | _ -> (Id_map.add id contact updated, events))
      by_id (Id_map.empty, [])
  in
  (updated, List.sort compare_events events)

let observe contact at_ms level =
  if level = contact.observed then contact
  else if level = contact.confirmed then
    { contact with observed = level; candidate = None }
  else
    let pending = {
      level;
      since_ms = at_ms;
      due_ms = deadline at_ms contact.duration_ms;
    } in
    { contact with observed = level; candidate = Some pending }

let step state command =
  let at_ms = match command with
    | Sample { at_ms; _ } | Advance { at_ms } -> at_ms
  in
  if Int64.compare at_ms 0L < 0 then
    Error (Printf.sprintf "Istante negativo: %Ld ms" at_ms)
  else if Int64.compare at_ms state.now_ms < 0 then
    Error
      (Printf.sprintf "Tempo regressivo: %Ld ms precede %Ld ms"
         at_ms state.now_ms)
  else
    let validation = match command with
      | Sample { id; _ } when not (Id_map.mem id state.by_id) ->
          Error (Printf.sprintf "Identificatore sconosciuto: %S" id)
      | _ -> Ok ()
    in
    match validation with
    | Error error -> Error error
    | Ok () ->
        let by_id, events = settle state.by_id at_ms in
        let by_id = match command with
          | Advance _ -> by_id
          | Sample { id; level; _ } ->
              let contact = Id_map.find id by_id in
              Id_map.add id (observe contact at_ms level) by_id
        in
        Ok ({ now_ms = at_ms; by_id }, events)

let snapshot state : snapshot =
  let contacts =
    Id_map.bindings state.by_id
    |> List.map (fun (id, contact) ->
         ({ id;
            confirmed_level = contact.confirmed;
            observed_level = contact.observed;
            pending = contact.candidate;
          } : contact_snapshot))
  in
  { at_ms = state.now_ms; contacts }
