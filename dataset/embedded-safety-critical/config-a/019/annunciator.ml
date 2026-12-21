type config = { id : string; priority : int }

type event =
  | Set_condition of string * bool
  | Acknowledge of string * int64

type indication = {
  id : string;
  priority : int;
  activation : int64;
  condition_present : bool;
  acknowledged : bool;
}

type output = { indications : indication list; attention : bool }

type entry = {
  priority : int;
  mutable current : indication option;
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
        invalid_arg ("Identificativo duplicato: " ^ config.id);
      Hashtbl.add entries config.id { priority = config.priority; current = None })
    configs;
  { entries; next_activation = Some 1L }

let snapshot t =
  let indications =
    Hashtbl.fold
      (fun _ entry acc ->
        match entry.current with None -> acc | Some indication -> indication :: acc)
      t.entries []
    |> List.sort (fun a b ->
           let by_priority = Int.compare b.priority a.priority in
           if by_priority <> 0 then by_priority
           else Int64.compare a.activation b.activation)
  in
  let attention =
    List.exists (fun i -> i.condition_present && not i.acknowledged) indications
  in
  { indications; attention }

let handle t event =
  (match event with
   | Set_condition (id, value) ->
       (match Hashtbl.find_opt t.entries id with
        | None -> ()
        | Some entry ->
            let present =
              match entry.current with
              | None -> false
              | Some indication -> indication.condition_present
            in
            if value <> present then
              if value then
                (match t.next_activation with
                 | None -> failwith "Contatore delle attivazioni esaurito"
                 | Some activation ->
                     let indication =
                       { id; priority = entry.priority; activation;
                         condition_present = true; acknowledged = false }
                     in
                     let next =
                       if activation = Int64.max_int then None
                       else Some (Int64.succ activation)
                     in
                     entry.current <- Some indication;
                     t.next_activation <- next)
              else
                (match entry.current with
                 | None -> ()
                 | Some indication ->
                     entry.current <-
                       if indication.acknowledged then None
                       else Some { indication with condition_present = false }))
   | Acknowledge (id, activation) ->
       (match Hashtbl.find_opt t.entries id with
        | None -> ()
        | Some entry ->
            (match entry.current with
             | Some indication when indication.activation = activation ->
                 entry.current <-
                   if indication.condition_present then
                     Some { indication with acknowledged = true }
                   else None
             | _ -> ())));
  snapshot t
