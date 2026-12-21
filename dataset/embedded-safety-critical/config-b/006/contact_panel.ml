module String_map = Map.Make (String)

type config = {
  id : string;
  initial_level : bool;
  duration_ms : int64;
}

type command =
  | Sample of { time_ms : int64; id : string; level : bool }
  | Advance of { time_ms : int64 }

type event = {
  id : string;
  level : bool;
  time_ms : int64;
}

type pending = {
  level : bool;
  since_ms : int64;
  deadline_ms : int64 option;
}

type contact_snapshot = {
  id : string;
  confirmed_level : bool;
  pending : pending option;
}

type contact = {
  duration_ms : int64;
  confirmed_level : bool;
  pending : pending option;
}

type t = {
  time_ms : int64;
  contacts : contact String_map.t;
}

let create configs =
  let rec add contacts = function
    | [] -> Ok { time_ms = 0L; contacts }
    | (config : config) :: rest ->
        if Int64.compare config.duration_ms 0L <= 0 then
          Error (Printf.sprintf "La durata del contatto %S deve essere positiva" config.id)
        else if String_map.mem config.id contacts then
          Error (Printf.sprintf "Identificatore duplicato: %S" config.id)
        else
          let contact = {
            duration_ms = config.duration_ms;
            confirmed_level = config.initial_level;
            pending = None;
          } in
          add (String_map.add config.id contact contacts) rest
  in
  add String_map.empty configs

let deadline time_ms duration_ms =
  if Int64.compare time_ms (Int64.sub Int64.max_int duration_ms) > 0 then
    None
  else
    Some (Int64.add time_ms duration_ms)

let compare_events (a : event) (b : event) =
  let by_time = Int64.compare a.time_ms b.time_ms in
  if by_time <> 0 then by_time else String.compare a.id b.id

let step state command =
  let time_ms = match command with
    | Sample { time_ms; _ } | Advance { time_ms } -> time_ms
  in
  if Int64.compare time_ms 0L < 0 then
    Error "L'istante deve essere non negativo"
  else if Int64.compare time_ms state.time_ms < 0 then
    Error (Printf.sprintf "Istante regressivo: %Ld precede %Ld" time_ms state.time_ms)
  else
    let unknown = match command with
      | Sample { id; _ } when not (String_map.mem id state.contacts) -> Some id
      | _ -> None
    in
    match unknown with
    | Some id -> Error (Printf.sprintf "Identificatore sconosciuto: %S" id)
    | None ->
        let contacts, events =
          String_map.fold
            (fun id contact (contacts, events) ->
              match contact.pending with
              | Some { level; deadline_ms = Some due; _ }
                when Int64.compare due time_ms <= 0 ->
                  let contact = { contact with confirmed_level = level; pending = None } in
                  let event : event = { id; level; time_ms = due } in
                  (String_map.add id contact contacts, event :: events)
              | _ -> (String_map.add id contact contacts, events))
            state.contacts (String_map.empty, [])
        in
        let contacts = match command with
          | Advance _ -> contacts
          | Sample { id; level; _ } ->
              let contact = String_map.find id contacts in
              let observed = match contact.pending with
                | Some pending -> pending.level
                | None -> contact.confirmed_level
              in
              if Bool.equal level observed then contacts
              else if Bool.equal level contact.confirmed_level then
                String_map.add id { contact with pending = None } contacts
              else
                let pending = {
                  level;
                  since_ms = time_ms;
                  deadline_ms = deadline time_ms contact.duration_ms;
                } in
                String_map.add id { contact with pending = Some pending } contacts
        in
        Ok ({ time_ms; contacts }, List.sort compare_events events)

let snapshot state =
  String_map.bindings state.contacts
  |> List.map (fun (id, contact) ->
       { id; confirmed_level = contact.confirmed_level; pending = contact.pending })
