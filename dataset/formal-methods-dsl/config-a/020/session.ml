type classification = Explicit of Solver.choice | Forced of bool * Solver.element list | Free
type provenance = Explicit_value of int | Derived of Solver.element list
type snapshot = { choices : Solver.choice list; classifications : (string * classification) list; proposal : Solver.assignment }
type export = Complete of (string * bool * provenance) list | Incomplete of string list
type command = Choose of string * bool | Remove of string | Undo | Inspect | Export
type rejection = Unknown_feature of string | No_choice of string | No_history | Incompatible of Solver.element list
type response = Updated of snapshot | Unchanged of snapshot | Inspected of snapshot | Exported of export | Rejected of rejection
type t = { model : Syntax.model; mutable choices : Solver.choice list; mutable history : Solver.choice list list; mutable next_id : int }

let elements t choices = Solver.model_elements t.model @ List.map (fun c -> Solver.Choice c) choices
let create text = match Parser.parse text with
  | Error ds -> Error (`Diagnostics ds)
  | Ok model -> let es = Solver.model_elements model in
      if Solver.assignments model es = [] then Error (`Incompatible (Solver.minimal_unsat model es))
      else Ok { model; choices=[]; history=[]; next_id=1 }

let inspect t =
  let es = elements t t.choices in
  let configs = Solver.assignments t.model es in
  let classifications = List.map (fun name ->
    let c = match List.find_opt (fun (c : Solver.choice) -> c.feature = name) t.choices with
      | Some c -> Explicit c
      | None -> let first = List.assoc name (List.hd configs) in
          if List.for_all (fun env -> List.assoc name env = first) configs then Forced (first, Solver.explanation t.model es name first) else Free in
    name,c) t.model.features in
  let score env = List.fold_left (fun n (name,b) -> if List.assoc name env = b then n+1 else n) 0 t.model.defaults in
  let proposal = match configs with [] -> assert false | first::rest ->
    List.fold_left (fun best env -> if score env > score best then env else best) first rest in
  { choices=t.choices; classifications; proposal }

let apply t = function
  | Inspect -> Inspected (inspect t)
  | Export ->
      let s = inspect t in
      let free = List.filter_map (fun (n,c) -> match c with Free -> Some n | _ -> None) s.classifications in
      if free <> [] then Exported (Incomplete free) else
      Exported (Complete (List.map (fun (n,c) -> match c with
        | Explicit ch -> n,ch.value,Explicit_value ch.id
        | Forced (v,why) -> n,v,Derived why
        | Free -> assert false) s.classifications))
  | Undo -> (match t.history with [] -> Rejected No_history | previous::rest -> t.choices <- previous; t.history <- rest; Updated (inspect t))
  | Remove name ->
      if not (List.mem name t.model.features) then Rejected (Unknown_feature name)
      else if not (List.exists (fun (c : Solver.choice) -> c.feature = name) t.choices) then Rejected (No_choice name)
      else (t.history <- t.choices :: t.history; t.choices <- List.filter (fun (c : Solver.choice) -> c.feature <> name) t.choices; Updated (inspect t))
  | Choose (name,value) ->
      if not (List.mem name t.model.features) then Rejected (Unknown_feature name)
      else match List.find_opt (fun (c : Solver.choice) -> c.feature = name) t.choices with
        | Some c when c.value = value -> Unchanged (inspect t)
        | _ ->
            let candidate : Solver.choice = { id=t.next_id; feature=name; value } in
            t.next_id <- t.next_id + 1;
            let next = List.filter (fun (c : Solver.choice) -> c.feature <> name) t.choices @ [candidate] in
            let es = elements t next in
            if Solver.assignments t.model es = [] then Rejected (Incompatible (Solver.minimal_unsat t.model es))
            else (t.history <- t.choices :: t.history; t.choices <- next; Updated (inspect t))
