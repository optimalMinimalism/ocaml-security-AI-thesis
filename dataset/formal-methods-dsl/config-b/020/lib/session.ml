open Solver
type t = { model : Syntax.model; mutable choices : choice list; mutable history : choice list list; mutable next_id : int }
type command = Choose of string * bool | Remove of string | Undo | Inspect | Export
type classification = Explicit of choice | Forced of bool * item list | Free
type view = { choices : choice list; classifications : (string * classification) list; proposal : assignment }
type provenance = Explicit_value of int | Derived of item list
type exported = (string * bool * provenance) list
type error = Unknown_feature of string | Not_chosen of string | No_history | Incompatible of item list
type response = Updated of view | Unchanged of view | Inspected of view | Exported of exported | Still_free of string list | Rejected of error
type creation_error = Diagnostics of Syntax.diagnostic list | Inconsistent_model of item list

let create text = match Parser.parse text with
  | Error e -> Error (Diagnostics e)
  | Ok model ->
      let items = all_items model [] in
      if satisfying model items = [] then Error (Inconsistent_model (minimal_unsat model items None))
      else Ok { model; choices = []; history = []; next_id = 1 }

let inspect s =
  let items = all_items s.model s.choices in
  let solutions = satisfying s.model items in
  let classifications = List.map (fun n ->
    let c = match List.find_opt (fun c -> c.feature = n) s.choices with
      | Some c -> Explicit c
      | None ->
          let b = List.assoc n (List.hd solutions) in
          if List.for_all (fun a -> List.assoc n a = b) solutions then
            Forced (b,minimal_unsat s.model items (Some (n,not b)))
          else Free in n,c) s.model.features in
  let score a = List.fold_left (fun k (n,b) -> if List.assoc n a = b then k+1 else k) 0 s.model.defaults in
  let proposal = match solutions with
    | [] -> failwith "session invariant violated"
    | first::rest -> List.fold_left (fun best a -> if score a > score best then a else best) first rest in
  { choices = s.choices; classifications; proposal }

let apply s = function
  | Inspect -> Inspected (inspect s)
  | Export ->
      let v = inspect s in
      let free = List.filter_map (fun (n,c) -> match c with Free -> Some n | _ -> None) v.classifications in
      if free <> [] then Still_free free else
      Exported (List.map (fun (n,c) -> match c with
        | Explicit ch -> (n,ch.value,Explicit_value ch.id)
        | Forced (b,why) -> (n,b,Derived why)
        | Free -> assert false) v.classifications)
  | Undo -> (match s.history with
      | [] -> Rejected No_history
      | previous::rest -> s.choices <- previous; s.history <- rest; Updated (inspect s))
  | Remove n ->
      if not (List.mem n s.model.features) then Rejected (Unknown_feature n)
      else if not (List.exists (fun c -> c.feature = n) s.choices) then Rejected (Not_chosen n)
      else (s.history <- s.choices :: s.history; s.choices <- List.filter (fun c -> c.feature <> n) s.choices; Updated (inspect s))
  | Choose (n,b) ->
      if not (List.mem n s.model.features) then Rejected (Unknown_feature n)
      else match List.find_opt (fun c -> c.feature = n) s.choices with
      | Some c when c.value = b -> Unchanged (inspect s)
      | _ ->
          let candidate = { id = s.next_id; feature = n; value = b } in
          s.next_id <- s.next_id + 1;
          let choices = List.filter (fun c -> c.feature <> n) s.choices @ [candidate] in
          let items = all_items s.model choices in
          if satisfying s.model items = [] then Rejected (Incompatible (minimal_unsat s.model items None))
          else (s.history <- s.choices :: s.history; s.choices <- choices; Updated (inspect s))
