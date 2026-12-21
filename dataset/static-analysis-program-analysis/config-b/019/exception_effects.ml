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

let unique_set kind names =
  List.fold_left
    (fun acc name ->
      if String_set.mem name acc then
        invalid_arg ("duplicate " ^ kind ^ ": " ^ name);
      String_set.add name acc)
    String_set.empty names

let require_member kind members name =
  if not (String_set.mem name members) then
    invalid_arg ("unknown " ^ kind ^ ": " ^ name)

let analyze (program : program) : report =
  let exceptions = unique_set "exception" program.exceptions in
  let procedure_names =
    unique_set "procedure" (List.map (fun (p : procedure) -> p.name) program.procedures)
  in
  let rec validate = function
    | Noop -> ()
    | Raise name -> require_member "exception" exceptions name
    | Call name -> require_member "procedure" procedure_names name
    | Sequence children | Choice children -> List.iter validate children
    | Handle (body, handlers) ->
        validate body;
        ignore (unique_set "handler" (List.map fst handlers));
        List.iter
          (fun (name, handler) ->
            require_member "exception" exceptions name;
            validate handler)
          handlers
  in
  List.iter
    (fun (p : procedure) ->
      validate p.body;
      Option.iter (List.iter (require_member "exception" exceptions)) p.declared)
    program.procedures;
  let rec effect env = function
    | Noop -> String_set.empty
    | Raise name -> String_set.singleton name
    | Call name -> String_map.find name env
    | Sequence children | Choice children ->
        List.fold_left
          (fun acc child -> String_set.union acc (effect env child))
          String_set.empty children
    | Handle (body, handlers) ->
        let protected = effect env body in
        let handled =
          List.fold_left
            (fun acc (name, _) -> String_set.add name acc)
            String_set.empty handlers
        in
        List.fold_left
          (fun acc (name, handler) ->
            if String_set.mem name protected then
              String_set.union acc (effect env handler)
            else acc)
          (String_set.diff protected handled) handlers
  in
  let initial =
    List.fold_left
      (fun env (p : procedure) -> String_map.add p.name String_set.empty env)
      String_map.empty program.procedures
  in
  let rec fixed_point env =
    let next =
      List.fold_left
        (fun acc (p : procedure) -> String_map.add p.name (effect env p.body) acc)
        String_map.empty program.procedures
    in
    if String_map.equal String_set.equal env next then env else fixed_point next
  in
  let effects = fixed_point initial in
  let sorted =
    List.sort (fun (a : procedure) (b : procedure) -> String.compare a.name b.name)
      program.procedures
  in
  List.map
    (fun (p : procedure) ->
      let inferred = String_map.find p.name effects in
      let undeclared, declared_not_inferred =
        match p.declared with
        | None -> (None, None)
        | Some names ->
            let declared = List.fold_left (fun s n -> String_set.add n s) String_set.empty names in
            (Some (String_set.elements (String_set.diff inferred declared)),
             Some (String_set.elements (String_set.diff declared inferred)))
      in
      { name = p.name; inferred = String_set.elements inferred;
        undeclared; declared_not_inferred })
    sorted
