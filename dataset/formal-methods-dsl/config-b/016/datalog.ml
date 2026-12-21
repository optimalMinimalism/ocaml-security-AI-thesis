type term = Const of string | Var of string

type atom = { predicate : string; terms : term list }
type rule = { head : atom; body : atom list }
type fact = { predicate : string; arguments : string list }

type origin = Fact of int | Rule of int | Query

type error =
  | Arity_mismatch of { origin : origin; predicate : string; expected : int; actual : int }
  | Variable_in_fact of { fact_index : int; variable : string }
  | Empty_body of { rule_index : int }
  | Unsafe_head_variable of { rule_index : int; variable : string }

type substitution = (string * string) list

type explanation =
  | Initial of fact
  | Derived of { fact : fact; rule_index : int; premises : explanation list }

module StringMap = Map.Make (String)
module StringSet = Set.Make (String)
module FactOrd = struct type t = fact let compare = compare end
module FactMap = Map.Make (FactOrd)
module FactSet = Set.Make (FactOrd)
module AnswerSet = Set.Make (struct type t = substitution let compare = compare end)

type provenance = Input | By_rule of int * fact list
type database = { entries : provenance FactMap.t; arities : int StringMap.t }

let variables atom =
  List.fold_left (fun acc -> function Const _ -> acc | Var v -> StringSet.add v acc)
    StringSet.empty atom.terms

let validate facts rules goal =
  let arities = ref StringMap.empty in
  let errors = ref [] in
  let add e = errors := e :: !errors in
  let check origin atom =
    let actual = List.length atom.terms in
    match StringMap.find_opt atom.predicate !arities with
    | None -> arities := StringMap.add atom.predicate actual !arities
    | Some expected when expected <> actual ->
        add (Arity_mismatch { origin; predicate = atom.predicate; expected; actual })
    | Some _ -> ()
  in
  List.iteri (fun i atom ->
    check (Fact i) atom;
    StringSet.iter (fun variable -> add (Variable_in_fact { fact_index = i; variable }))
      (variables atom)) facts;
  List.iteri (fun i rule ->
    check (Rule i) rule.head;
    List.iter (check (Rule i)) rule.body;
    if rule.body = [] then add (Empty_body { rule_index = i });
    let body_vars = List.fold_left (fun acc atom -> StringSet.union acc (variables atom))
      StringSet.empty rule.body in
    StringSet.iter (fun variable -> add (Unsafe_head_variable { rule_index = i; variable }))
      (StringSet.diff (variables rule.head) body_vars)) rules;
  check Query goal;
  (!arities, List.rev !errors)

let fact_of_ground_atom atom =
  { predicate = atom.predicate;
    arguments = List.map (function Const s -> s | Var _ -> assert false) atom.terms }

let match_atom atom fact env =
  if atom.predicate <> fact.predicate || List.length atom.terms <> List.length fact.arguments
  then None
  else
    let rec loop terms args env = match terms, args with
      | [], [] -> Some env
      | Const c :: ts, a :: rest when c = a -> loop ts rest env
      | Var v :: ts, a :: rest ->
          (match StringMap.find_opt v env with
           | None -> loop ts rest (StringMap.add v a env)
           | Some old when old = a -> loop ts rest env
           | Some _ -> None)
      | _ -> None
    in loop atom.terms fact.arguments env

let instantiate atom env =
  { predicate = atom.predicate;
    arguments = List.map (function Const c -> c | Var v -> StringMap.find v env) atom.terms }

let materialize input rules goal =
  let arities, errors = validate input rules goal in
  if errors <> [] then Error errors else
  let initial = List.fold_left (fun acc atom ->
    FactMap.add (fact_of_ground_atom atom) Input acc) FactMap.empty input in
  let rec rounds known =
    let available = List.map fst (FactMap.bindings known) in
    let candidates = ref FactMap.empty in
    List.iteri (fun rule_index rule ->
      let rec join env premises = function
        | [] ->
            let derived = instantiate rule.head env in
            if not (FactMap.mem derived known) then begin
              let candidate = (rule_index, List.rev premises) in
              match FactMap.find_opt derived !candidates with
              | None -> candidates := FactMap.add derived candidate !candidates
              | Some previous when compare candidate previous < 0 ->
                  candidates := FactMap.add derived candidate !candidates
              | Some _ -> ()
            end
        | atom :: rest ->
            List.iter (fun fact -> match match_atom atom fact env with
              | None -> ()
              | Some env' -> join env' (fact :: premises) rest) available
      in join StringMap.empty [] rule.body) rules;
    if FactMap.is_empty !candidates then known
    else
      let next = FactMap.fold (fun fact (index, premises) acc ->
        FactMap.add fact (By_rule (index, premises)) acc) !candidates known in
      rounds next
  in
  Ok { entries = rounds initial; arities }

let facts db = List.map fst (FactMap.bindings db.entries)

let query db atom =
  let actual = List.length atom.terms in
  match StringMap.find_opt atom.predicate db.arities with
  | Some expected when expected <> actual ->
      Error [Arity_mismatch { origin = Query; predicate = atom.predicate; expected; actual }]
  | _ ->
      let answers = FactMap.fold (fun fact _ acc ->
        match match_atom atom fact StringMap.empty with
        | None -> acc
        | Some env -> AnswerSet.add (StringMap.bindings env) acc)
        db.entries AnswerSet.empty in
      Ok (AnswerSet.elements answers)

let explain db target =
  let rec build fact =
    match FactMap.find_opt fact db.entries with
    | None -> None
    | Some Input -> Some (Initial fact)
    | Some (By_rule (rule_index, premises)) ->
        let rec build_all = function
          | [] -> Some []
          | f :: rest ->
              (match build f, build_all rest with
               | Some tree, Some trees -> Some (tree :: trees)
               | _ -> None)
        in
        Option.map (fun premises -> Derived { fact; rule_index; premises }) (build_all premises)
  in build target
