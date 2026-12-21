type term = Const of string | Var of string

type atom = { predicate : string; terms : term list }
type rule = { head : atom; body : atom list }
type fact = { predicate : string; arguments : string list }

type origin = Fact of int | Rule of int | Query

type error =
  | Arity_mismatch of { origin : origin; predicate : string; expected : int; actual : int }
  | Non_ground_fact of { index : int; variable : string }
  | Empty_body of { index : int }
  | Unsafe_head_variable of { index : int; variable : string }

type substitution = (string * string) list

type explanation =
  | Initial of fact
  | Derived of { fact : fact; rule_index : int; premises : explanation list }

module FactOrd = struct
  type t = fact
  let compare a b =
    let c = String.compare a.predicate b.predicate in
    if c <> 0 then c else compare a.arguments b.arguments
end
module FactMap = Map.Make (FactOrd)
module StringMap = Map.Make (String)
module StringSet = Set.Make (String)

type provenance = Leaf | Step of int * fact list
type database = { entries : provenance FactMap.t; arities : int StringMap.t }

let variables terms =
  List.fold_left (fun set -> function
    | Const _ -> set
    | Var v -> StringSet.add v set) StringSet.empty terms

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
  List.iteri (fun index atom ->
    check (Fact index) atom;
    StringSet.iter (fun variable -> add (Non_ground_fact { index; variable }))
      (variables atom.terms)) facts;
  List.iteri (fun index rule ->
    check (Rule index) rule.head;
    List.iter (check (Rule index)) rule.body;
    if rule.body = [] then add (Empty_body { index });
    let body_vars = List.fold_left (fun acc atom ->
      StringSet.union acc (variables atom.terms)) StringSet.empty rule.body in
    StringSet.iter (fun variable ->
      if not (StringSet.mem variable body_vars) then
        add (Unsafe_head_variable { index; variable })) (variables rule.head.terms)) rules;
  check Query goal;
  (!arities, List.rev !errors)

let match_atom atom fact env =
  if atom.predicate <> fact.predicate || List.length atom.terms <> List.length fact.arguments then None
  else
    let rec loop terms args env = match terms, args with
      | [], [] -> Some env
      | Const c :: ts, a :: rest when c = a -> loop ts rest env
      | Var v :: ts, a :: rest ->
          (match StringMap.find_opt v env with
           | None -> loop ts rest (StringMap.add v a env)
           | Some value when value = a -> loop ts rest env
           | Some _ -> None)
      | _ -> None
    in loop atom.terms fact.arguments env

let ground atom env =
  { predicate = atom.predicate;
    arguments = List.map (function Const c -> c | Var v -> StringMap.find v env) atom.terms }

let materialize initial rules goal =
  let arities, errors = validate initial rules goal in
  if errors <> [] then Error errors else
  let entries = List.fold_left (fun acc atom ->
    FactMap.add (ground atom StringMap.empty) Leaf acc) FactMap.empty initial in
  let rec rounds entries =
    let available = List.map fst (FactMap.bindings entries) in
    let candidates = ref FactMap.empty in
    List.iteri (fun index rule ->
      let rec join env premises = function
        | [] ->
            let derived = ground rule.head env in
            if not (FactMap.mem derived entries) then begin
              let premises = List.rev premises in
              let candidate = (index, premises) in
              match FactMap.find_opt derived !candidates with
              | None -> candidates := FactMap.add derived candidate !candidates
              | Some old when compare candidate old < 0 ->
                  candidates := FactMap.add derived candidate !candidates
              | Some _ -> ()
            end
        | atom :: rest ->
            List.iter (fun fact -> match match_atom atom fact env with
              | None -> ()
              | Some env' -> join env' (fact :: premises) rest) available
      in join StringMap.empty [] rule.body) rules;
    if FactMap.is_empty !candidates then entries
    else
      let entries' = FactMap.fold (fun fact (index, premises) acc ->
        FactMap.add fact (Step (index, premises)) acc) !candidates entries in
      rounds entries'
  in
  Ok { entries = rounds entries; arities }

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
        | Some env -> StringMap.bindings env :: acc) db.entries [] in
      Ok (List.sort_uniq compare answers)

let explain db fact =
  let rec build fact =
    match FactMap.find_opt fact db.entries with
    | None -> None
    | Some Leaf -> Some (Initial fact)
    | Some (Step (rule_index, premises)) ->
        let rec collect = function
          | [] -> Some []
          | f :: rest ->
              (match build f, collect rest with
               | Some e, Some es -> Some (e :: es)
               | _ -> None)
        in
        Option.map (fun premises -> Derived { fact; rule_index; premises }) (collect premises)
  in build fact
