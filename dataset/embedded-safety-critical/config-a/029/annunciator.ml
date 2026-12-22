module Id_map = Map.Make (String)

type config = {
  id : string;
  priority : int;
}

type signal = {
  id : string;
  priority : int;
  activation : int64;
  condition_present : bool;
  acknowledged : bool;
}

type event =
  | Set_condition of string * bool
  | Acknowledge of string * int64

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
  next_activation : int64;
  exhausted : bool;
}

exception Activation_counter_exhausted

let create (configs : config list) : t =
  let entries =
    List.fold_left
      (fun entries (config : config) ->
        if Id_map.mem config.id entries then
          invalid_arg ("Annunciator.create: identificativo duplicato: " ^ config.id);
        Id_map.add config.id
          { priority = config.priority; current = None }
          entries)
      Id_map.empty configs
  in
  { entries; next_activation = 1L; exhausted = false }

let snapshot (state : t) : snapshot =
  let signals =
    Id_map.fold
      (fun _ (entry : entry) acc ->
        match entry.current with
        | None -> acc
        | Some signal -> signal :: acc)
      state.entries []
    |> List.sort (fun (a : signal) (b : signal) ->
           let priority_order = Int.compare b.priority a.priority in
           if priority_order <> 0 then priority_order
           else Int64.compare a.activation b.activation)
  in
  let attention =
    List.exists
      (fun (signal : signal) ->
        signal.condition_present && not signal.acknowledged)
      signals
  in
  { signals; attention }

let replace_current state id entry current =
  { state with
    entries = Id_map.add id { entry with current } state.entries }

let activate state id (entry : entry) =
  if state.exhausted then raise Activation_counter_exhausted;
  let activation = state.next_activation in
  let signal =
    { id;
      priority = entry.priority;
      activation;
      condition_present = true;
      acknowledged = false }
  in
  let state = replace_current state id entry (Some signal) in
  if Int64.equal activation Int64.max_int then
    { state with exhausted = true }
  else
    { state with next_activation = Int64.succ activation }

let apply state = function
  | Set_condition (id, present) ->
      (match Id_map.find_opt id state.entries with
       | None -> state
       | Some entry ->
           match entry.current with
           | None ->
               if present then activate state id entry else state
           | Some signal ->
               if Bool.equal present signal.condition_present then state
               else if present then activate state id entry
               else if signal.acknowledged then
                 replace_current state id entry None
               else
                 replace_current state id entry
                   (Some { signal with condition_present = false }))
  | Acknowledge (id, activation) ->
      (match Id_map.find_opt id state.entries with
       | None -> state
       | Some entry ->
           match entry.current with
           | None -> state
           | Some signal ->
               if not (Int64.equal activation signal.activation)
                  || signal.acknowledged then
                 state
               else if signal.condition_present then
                 replace_current state id entry
                   (Some { signal with acknowledged = true })
               else
                 replace_current state id entry None)

let handle state event =
  let next_state = apply state event in
  (next_state, snapshot next_state)
