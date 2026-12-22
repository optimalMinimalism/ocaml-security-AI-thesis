type provenance = Explicit of int | Derived of Solver.item list
type classification = Fixed of bool * provenance | Free

type view = {
  choices : Solver.choice list;
  classifications : (string * classification) list;
  proposal : (string * bool) list;
  compatible_count : int;
}

type exported_value = {
  name : string;
  value : bool;
  provenance : provenance;
}

type creation_error =
  | Diagnostics of Syntax.diagnostic list
  | Inconsistent of Solver.item list

type command = Choose of string * bool | Remove of string | Undo | Inspect | Export

type command_error =
  | Unknown_feature of string
  | No_explicit_choice of string
  | Empty_history
  | Incompatible of { candidate : Solver.choice; core : Solver.item list }
  | Unresolved of string list

type response =
  | Updated of view
  | Unchanged of view
  | Undone of view
  | Inspected of view
  | Exported of exported_value list
  | Rejected of command_error

type t = {
  solver : Solver.t;
  base : Solver.assignment list;
  mutable current : view;
  mutable history : view list;
  mutable next_id : int;
}

let choice_items choices = List.map (fun c -> Solver.Choice c) choices

let compatible solver base choices =
  List.filter (fun assignment ->
    List.for_all (fun (c : Solver.choice) ->
      Solver.value solver assignment c.name = c.value) choices) base

let make_view solver choices models =
  let first = match models with
    | first :: _ -> first
    | [] -> invalid_arg "make_view: nessuna configurazione"
  in
  let items = Solver.constraint_items solver @ choice_items choices in
  let classifications = List.map (fun name ->
    let classification =
      match List.find_opt (fun (c : Solver.choice) -> c.name = name) choices with
      | Some c -> Fixed (c.value, Explicit c.id)
      | None ->
          let b = Solver.value solver first name in
          if List.for_all (fun a -> Solver.value solver a name = b) models then
            let explanation = Solver.minimal_unsat solver items
                ~opposite:(Some (name, not b)) in
            Fixed (b, Derived explanation)
          else Free
    in
    name, classification) (Solver.feature_names solver)
  in
  { choices; classifications;
    proposal = Solver.bindings solver (Solver.best solver models);
    compatible_count = List.length models }

let create text =
  match Parser.parse text with
  | Error errors -> Error (Diagnostics errors)
  | Ok model ->
      match Solver.create model with
      | Error errors -> Error (Diagnostics errors)
      | Ok solver ->
          let items = Solver.constraint_items solver in
          let base = Solver.models solver items in
          if base = [] then
            Error (Inconsistent (Solver.minimal_unsat solver items ~opposite:None))
          else
            let current = make_view solver [] base in
            Ok { solver; base; current; history = []; next_id = 1 }

let inspect t = t.current

let commit t choices models =
  let next = make_view t.solver choices models in
  t.history <- t.current :: t.history;
  t.current <- next;
  Updated next

let apply t = function
  | Inspect -> Inspected t.current
  | Export ->
      let free = List.filter_map (fun (name, classification) ->
        match classification with Free -> Some name | Fixed _ -> None)
          t.current.classifications in
      if free <> [] then Rejected (Unresolved free)
      else
        let values = List.map (fun (name, classification) ->
          match classification with
          | Fixed (value, provenance) -> { name; value; provenance }
          | Free -> assert false) t.current.classifications
        in
        Exported values
  | Undo ->
      (match t.history with
       | [] -> Rejected Empty_history
       | previous :: rest ->
           t.current <- previous;
           t.history <- rest;
           Undone t.current)
  | Remove name ->
      if not (Solver.has_feature t.solver name) then Rejected (Unknown_feature name)
      else if not (List.exists (fun (c : Solver.choice) -> c.name = name)
                     t.current.choices) then
        Rejected (No_explicit_choice name)
      else
        let choices = List.filter (fun (c : Solver.choice) -> c.name <> name)
            t.current.choices in
        let models = compatible t.solver t.base choices in
        commit t choices models
  | Choose (name, value) ->
      if not (Solver.has_feature t.solver name) then Rejected (Unknown_feature name)
      else
        match List.find_opt (fun (c : Solver.choice) -> c.name = name)
                t.current.choices with
        | Some c when c.value = value -> Unchanged t.current
        | _ ->
            let candidate : Solver.choice = { id = t.next_id; name; value } in
            t.next_id <- t.next_id + 1;
            let choices =
              List.filter (fun (c : Solver.choice) -> c.name <> name)
                t.current.choices @ [candidate]
            in
            let models = compatible t.solver t.base choices in
            if models = [] then
              let items = Solver.constraint_items t.solver @ choice_items choices in
              let core = Solver.minimal_unsat t.solver items ~opposite:None in
              Rejected (Incompatible { candidate; core })
            else commit t choices models
