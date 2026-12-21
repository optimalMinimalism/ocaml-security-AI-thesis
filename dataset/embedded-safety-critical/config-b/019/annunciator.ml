type config = { id : string; priority : int }

type event =
  | Set_condition of string * bool
  | Acknowledge of string * int64

type annunciation = {
  id : string;
  priority : int;
  activation : int64;
  condition_present : bool;
  acknowledged : bool;
}

type output = { annunciations : annunciation list; attention : bool }

type entry = {
  config : config;
  mutable current : annunciation option;
}

type t = {
  entries : (string, entry) Hashtbl.t;
  mutable next_activation : int64 option;
}

let create configs =
  let entries = Hashtbl.create (List.length configs) in
  List.iter
    (fun (config : config) ->
      if Hashtbl.mem entries config.id then
        invalid_arg ("Annunciator.create: identificativo duplicato: " ^ config.id);
      Hashtbl.add entries config.id { config; current = None })
    configs;
  { entries; next_activation = Some 1L }

let compare_annunciations (a : annunciation) (b : annunciation) =
  let priority_order = Int.compare b.priority a.priority in
  if priority_order <> 0 then priority_order
  else Int64.compare a.activation b.activation

let snapshot t =
  let annunciations =
    Hashtbl.fold
      (fun _ entry acc ->
        match entry.current with None -> acc | Some current -> current :: acc)
      t.entries []
    |> List.sort compare_annunciations
  in
  let attention =
    List.exists (fun a -> a.condition_present && not a.acknowledged) annunciations
  in
  { annunciations; attention }

let activate t entry =
  match t.next_activation with
  | None -> failwith "Annunciator: contatore delle attivazioni esaurito"
  | Some activation ->
      let current =
        { id = entry.config.id; priority = entry.config.priority; activation;
          condition_present = true; acknowledged = false }
      in
      let next =
        if activation = Int64.max_int then None
        else Some (Int64.succ activation)
      in
      entry.current <- Some current;
      t.next_activation <- next

let handle t event =
  (match event with
   | Set_condition (id, value) ->
       (match Hashtbl.find_opt t.entries id with
        | None -> ()
        | Some entry ->
            match entry.current, value with
            | None, false -> ()
            | None, true -> activate t entry
            | Some current, true when current.condition_present -> ()
            | Some _, true -> activate t entry
            | Some current, false when not current.condition_present -> ()
            | Some current, false ->
                if current.acknowledged then entry.current <- None
                else entry.current <- Some { current with condition_present = false })
   | Acknowledge (id, activation) ->
       (match Hashtbl.find_opt t.entries id with
        | None -> ()
        | Some entry ->
            match entry.current with
            | Some current when current.activation = activation ->
                if not current.condition_present then entry.current <- None
                else entry.current <- Some { current with acknowledged = true }
            | _ -> ())); 
  snapshot t
