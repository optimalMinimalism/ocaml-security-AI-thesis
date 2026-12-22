type command = Choose of string * bool | Remove of string | Undo | Inspect | Export
type classification =
  | Explicit of Solver.choice
  | Forced of bool * Solver.explanation
  | Free
type snapshot = {
  choices : Solver.choice list;
  classifications : (string * classification) list;
  proposal : Solver.assignment;
  compatible_count : int;
}
type provenance = Explicit_value of int | Derived of Solver.explanation
type exported_value = { feature : string; value : bool; provenance : provenance }
type command_error =
  | Unknown_feature of string
  | No_explicit_choice of string
  | No_history
  | Incompatible of { candidate : Solver.choice; core : Solver.explanation }
type response =
  | Updated of snapshot
  | Unchanged of snapshot
  | Inspected of snapshot
  | Exported of exported_value list
  | Incomplete of string list
  | Rejected of command_error
type creation_error =
  | Diagnostics of Syntax.diagnostic list
  | Inconsistent_model of Solver.explanation
type t = {
  solver : Solver.t;
  active : Solver.choice list;
  history : Solver.choice list list;
  next_id : int;
  view : snapshot;
}

let evidence solver active =
  Solver.model_evidence solver @ Solver.choice_evidence active

let compute solver active assignments =
  let es = evidence solver active in
  let first = List.hd assignments in
  let classifications = List.map (fun name ->
    let explicit = List.find_opt (fun (c : Solver.choice) -> c.feature = name) active in
    let classification = match explicit with
      | Some c -> Explicit c
      | None ->
          let value = List.assoc name first in
          if List.for_all (fun a -> List.assoc name a = value) assignments then
            Forced (value, Solver.explain solver es name value)
          else Free in
    name, classification) (Solver.feature_names solver) in
  let proposal = match Solver.proposed solver assignments with
    | Some a -> a | None -> assert false in
  { choices = active; classifications; proposal;
    compatible_count = List.length assignments }

let create text = match Parser.parse text with
  | Error errors -> Error (Diagnostics errors)
  | Ok model ->
      let solver = Solver.create model in
      let es = Solver.model_evidence solver in
      let assignments = Solver.solutions solver es in
      if assignments = [] then
        Error (Inconsistent_model (Solver.minimal_conflict solver es))
      else
        let view = compute solver [] assignments in
        Ok { solver; active = []; history = []; next_id = 1; view }

let inspect t = t.view
let reject t e = t, Rejected e
let without name choices =
  List.filter (fun (c : Solver.choice) -> c.feature <> name) choices

let apply t command =
  let update active history next_id assignments =
    let view = compute t.solver active assignments in
    let next = { t with active; history; next_id; view } in
    next, Updated view in
  let assignments active = Solver.solutions t.solver (evidence t.solver active) in
  let known name = List.mem name (Solver.feature_names t.solver) in
  match command with
  | Inspect -> t, Inspected t.view
  | Export ->
      let free = List.filter_map (fun (n,c) ->
        match c with Free -> Some n | _ -> None) t.view.classifications in
      if free <> [] then t, Incomplete free
      else
        let values = List.map (fun (feature, classification) ->
          match classification with
          | Explicit c -> { feature; value = c.value; provenance = Explicit_value c.id }
          | Forced (value, reason) -> { feature; value; provenance = Derived reason }
          | Free -> assert false) t.view.classifications in
        t, Exported values
  | Undo ->
      (match t.history with
      | [] -> reject t No_history
      | previous :: rest -> update previous rest t.next_id (assignments previous))
  | Remove name ->
      if not (known name) then reject t (Unknown_feature name)
      else if not (List.exists (fun (c : Solver.choice) -> c.feature = name) t.active) then
        reject t (No_explicit_choice name)
      else
        let active = without name t.active in
        update active (t.active :: t.history) t.next_id (assignments active)
  | Choose (name, value) ->
      if not (known name) then reject t (Unknown_feature name)
      else if List.exists (fun (c : Solver.choice) ->
        c.feature = name && c.value = value) t.active then t, Unchanged t.view
      else
        let candidate : Solver.choice = { id = t.next_id; feature = name; value } in
        let active = without name t.active @ [candidate] in
        let compatible = assignments active in
        if compatible = [] then
          let core = Solver.minimal_conflict t.solver (evidence t.solver active) in
          (* Solo l'allocatore avanza: scelte, storia e vista restano identiche. *)
          reject { t with next_id = t.next_id + 1 } (Incompatible { candidate; core })
        else update active (t.active :: t.history) (t.next_id + 1) compatible
