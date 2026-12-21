module String_set = Set.Make (String)
module String_map = Map.Make (String)

type expr =
  | Noop
  | Raise of string
  | Call of string
  | Sequence of expr list
  | Choice of expr list
  | Handle of expr * (string * expr) list

type procedure = {
  name : string;
  body : expr;
  declared : string list option;
}

type program = {
  exceptions : string list;
  procedures : procedure list;
}

type procedure_report = {
  name : string;
  inferred : string list;
  undeclared : string list option;
  declared_not_inferred : string list option;
}

type report = procedure_report list

let rec effects environment = function
  | Noop -> String_set.empty
  | Raise name -> String_set.singleton name
  | Call name -> String_map.find name environment
  | Sequence children | Choice children ->
      List.fold_left
        (fun acc child -> String_set.union acc (effects environment child))
        String_set.empty children
  | Handle (body, handlers) ->
      let protected_effects = effects environment body in
      List.fold_left
        (fun acc (name, handler) ->
          if String_set.mem name protected_effects then
            String_set.union (String_set.remove name acc)
              (effects environment handler)
          else acc)
        (* Remove all handled exceptions before adding any handler effects, so
           handlers cannot catch exceptions produced by other handlers. *)
        (List.fold_left
           (fun acc (name, _) -> String_set.remove name acc)
           protected_effects handlers)
        []
      |> fun unhandled ->
      List.fold_left
        (fun acc (name, handler) ->
          if String_set.mem name protected_effects then
            String_set.union acc (effects environment handler)
          else acc)
        unhandled handlers

let analyze program =
  let initial =
    List.fold_left
      (fun env procedure -> String_map.add procedure.name String_set.empty env)
      String_map.empty program.procedures
  in
  let rec fixed_point environment =
    let next =
      List.fold_left
        (fun acc procedure ->
          String_map.add procedure.name (effects environment procedure.body) acc)
        String_map.empty program.procedures
    in
    if String_map.equal String_set.equal environment next then next
    else fixed_point next
  in
  let inferred = fixed_point initial in
  List.map
    (fun procedure ->
      let actual = String_map.find procedure.name inferred in
      let undeclared, declared_not_inferred =
        match procedure.declared with
        | None -> None, None
        | Some names ->
            let declared = List.fold_left (fun s n -> String_set.add n s) String_set.empty names in
            Some (String_set.elements (String_set.diff actual declared)),
            Some (String_set.elements (String_set.diff declared actual))
      in
      { name = procedure.name; inferred = String_set.elements actual;
        undeclared; declared_not_inferred })
    program.procedures
  |> List.sort (fun a b -> String.compare a.name b.name)
