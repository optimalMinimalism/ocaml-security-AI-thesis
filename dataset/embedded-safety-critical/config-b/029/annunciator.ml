module Id_map = Map.Make (String)

type config = {
  id : string;
  priority : int;
}

type event =
  | Set_condition of string * bool
  | Acknowledge of string * int64

type signal = {
  id : string;
  priority : int;
  activation : int64;
  condition : bool;
  acknowledged : bool;
}

type snapshot = {
  signals : signal list;
  attention : bool;
}

type entry = {
  priority : int;
  current : signal option;
}

type t = {
  entries : entry Id_map.t;
  next_activation : int64 option;
}

let create (configs : config list) : t =
  let entries =
    List.fold_left
      (fun entries (config : config) ->
        if Id_map.mem config.id entries then
          invalid_arg ("Annunciator.create: identificativo duplicato: " ^ config.id);
        Id_map.add config.id
          { priority = config.priority; current = None } entries)
      Id_map.empty configs
  in
  { entries; next_activation = Some 1L }

let snapshot (state : t) : snapshot =
  let signals =
    Id_map.fold
      (fun _ entry acc ->
        match entry.current with
        | None -> acc
        | Some signal -> signal :: acc)
      state.entries []
    |> List.sort (fun (a : signal) (b : signal) ->
           let by_priority = Int.compare b.priority a.priority in
           if by_priority <> 0 then by_priority
           else Int64.compare a.activation b.activation)
  in
  let attention =
    List.exists
      (fun (signal : signal) -> signal.condition && not signal.acknowledged)
      signals
  in
  { signals; attention }

let replace state id entry =
  { state with entries = Id_map.add id entry state.entries }

let activate state id entry =
  match state.next_activation with
  | None ->
      invalid_arg "Annunciator.handle: contatore delle attivazioni esaurito"
  | Some activation ->
      let signal =
        { id; priority = entry.priority; activation;
          condition = true; acknowledged = false }
      in
      let next_activation =
        if Int64.equal activation Int64.max_int then None
        else Some (Int64.succ activation)
      in
      { entries =
          Id_map.add id { entry with current = Some signal } state.entries;
        next_activation }

let apply state event =
  let id =
    match event with
    | Set_condition (id, _) | Acknowledge (id, _) -> id
  in
  match Id_map.find_opt id state.entries with
  | None -> state
  | Some entry ->
      match event with
      | Set_condition (_, present) ->
          let was_present =
            match entry.current with
            | None -> false
            | Some signal -> signal.condition
          in
          if present = was_present then state
          else if present then activate state id entry
          else
            (match entry.current with
             | None -> state
             | Some signal ->
                 let current =
                   if signal.acknowledged then None
                   else Some { signal with condition = false }
                 in
                 replace state id { entry with current })
      | Acknowledge (_, activation) ->
          match entry.current with
          | Some signal
            when Int64.equal activation signal.activation
                 && not signal.acknowledged ->
              let current =
                if signal.condition then
                  Some { signal with acknowledged = true }
                else None
              in
              replace state id { entry with current }
          | _ -> state

let handle state event =
  let state = apply state event in
  state, snapshot state
