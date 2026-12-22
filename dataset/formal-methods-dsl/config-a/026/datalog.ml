type term = Const of string | Var of string

type atom = { predicate : string; terms : term list }
type rule = { head : atom; body : atom list }
type fact = { predicate_name : string; arguments : string list }
type substitution = (string * string) list

type origin = Fact of int | Rule of int | Query

type error =
  | Arity_mismatch of {
      origin : origin;
      predicate : string;
      expected : int;
      actual : int;
    }
  | Non_ground_fact of { origin : origin; variable : string }
  | Unsafe_head_variable of { origin : origin; variable : string }
  | Empty_body of { origin : origin }

type explanation =
  | Initial of fact
  | Derived of {
      fact : fact;
      rule_index : int;
      premises : explanation list;
    }

module Strings = Map.Make (String)
module Names = Set.Make (String)

module Fact_order = struct
  type t = fact
  let compare a b =
    let c = String.compare a.predicate_name b.predicate_name in
    if c <> 0 then c else List.compare String.compare a.arguments b.arguments
end

module Facts = Set.Make (Fact_order)
module Fact_map = Map.Make (Fact_order)

module Answer_set = Set.Make (struct
  type t = substitution
  let compare = List.compare (fun (x, a) (y, b) ->
    let c = String.compare x y in
    if c <> 0 then c else String.compare a b)
end)

type reason = Given | By of int * fact list

type database = {
  contents : Facts.t;
  reasons : reason Fact_map.t;
  arities : int Strings.t;
}

let variables (a : atom) =
  List.fold_left (fun acc -> function
    | Const _ -> acc
    | Var v -> Names.add v acc) Names.empty a.terms

let validate initial_arities input_facts rules query_atom =
  let arities = ref initial_arities in
  let errors = ref [] in
  let report e = errors := e :: !errors in
  let check_atom origin (a : atom) =
    let actual = List.length a.terms in
    match Strings.find_opt a.predicate !arities with
    | None -> arities := Strings.add a.predicate actual !arities
    | Some expected when expected <> actual ->
        report (Arity_mismatch {
          origin; predicate = a.predicate; expected; actual })
    | Some _ -> ()
  in
  List.iteri (fun i a ->
    let origin = Fact i in
    check_atom origin a;
    Names.iter (fun variable ->
      report (Non_ground_fact { origin; variable })) (variables a)
  ) input_facts;
  List.iteri (fun i r ->
    let origin = Rule i in
    check_atom origin r.head;
    List.iter (check_atom origin) r.body;
    if r.body = [] then report (Empty_body { origin });
    let body_vars = List.fold_left (fun acc a ->
      Names.union acc (variables a)) Names.empty r.body in
    Names.iter (fun variable ->
      report (Unsafe_head_variable { origin; variable }))
      (Names.diff (variables r.head) body_vars)
  ) rules;
  Option.iter (check_atom Query) query_atom;
  (!arities, List.rev !errors)

(* Match one atom under an existing substitution. Repeated variables must
   agree, including variables already bound by an earlier body atom. *)
let match_fact env (a : atom) (f : fact) =
  if a.predicate <> f.predicate_name then None
  else
    let rec loop env terms values =
      match terms, values with
      | [], [] -> Some env
      | Const c :: ts, v :: vs when String.equal c v -> loop env ts vs
      | Var x :: ts, v :: vs ->
          (match Strings.find_opt x env with
           | None -> loop (Strings.add x v env) ts vs
           | Some old when String.equal old v -> loop env ts vs
           | Some _ -> None)
      | _ -> None
    in
    loop env a.terms f.arguments

let instantiate env (a : atom) =
  { predicate_name = a.predicate;
    arguments = List.map (function
      | Const c -> c
      | Var v -> Strings.find v env) a.terms }

(* Each premise is selected exclusively from the previous round's snapshot. *)
let body_matches snapshot body =
  let rows = List.fold_left (fun rows atom ->
    List.fold_left (fun acc (env, reversed_premises) ->
      Facts.fold (fun fact acc ->
        match match_fact env atom fact with
        | None -> acc
        | Some next -> (next, fact :: reversed_premises) :: acc
      ) snapshot acc
    ) [] rows
  ) [Strings.empty, []] body in
  List.map (fun (env, premises) -> env, List.rev premises) rows

let compare_derivation (i, xs) (j, ys) =
  let c = Int.compare i j in
  if c <> 0 then c else List.compare Fact_order.compare xs ys

let materialize ?query ~facts:input_facts ~rules () =
  let arities, errors = validate Strings.empty input_facts rules query in
  match errors with
  | _ :: _ -> Error errors
  | [] ->
      let initial = List.fold_left (fun acc a ->
        Facts.add (instantiate Strings.empty a) acc
      ) Facts.empty input_facts in
      let reasons = Facts.fold (fun f acc -> Fact_map.add f Given acc)
        initial Fact_map.empty in
      let rec rounds contents reasons =
        let candidates = List.fold_left (fun acc (index, rule) ->
          List.fold_left (fun acc (env, premises) ->
            let fact = instantiate env rule.head in
            if Facts.mem fact contents then acc
            else
              let candidate = index, premises in
              match Fact_map.find_opt fact acc with
              | Some old when compare_derivation old candidate <= 0 -> acc
              | _ -> Fact_map.add fact candidate acc
          ) acc (body_matches contents rule.body)
        ) Fact_map.empty (List.mapi (fun i r -> i, r) rules) in
        if Fact_map.is_empty candidates then { contents; reasons; arities }
        else
          let next_contents, next_reasons = Fact_map.fold
            (fun fact (index, premises) (fs, rs) ->
              Facts.add fact fs,
              Fact_map.add fact (By (index, premises)) rs)
            candidates (contents, reasons)
          in
          rounds next_contents next_reasons
      in
      Ok (rounds initial reasons)

let facts db = Facts.elements db.contents

let query db atom =
  let _, errors = validate db.arities [] [] (Some atom) in
  match errors with
  | _ :: _ -> Error errors
  | [] ->
      let answers = Facts.fold (fun fact acc ->
        match match_fact Strings.empty atom fact with
        | None -> acc
        | Some env -> Answer_set.add (Strings.bindings env) acc
      ) db.contents Answer_set.empty in
      Ok (Answer_set.elements answers)

let explain db fact =
  let rec build fact =
    match Fact_map.find fact db.reasons with
    | Given -> Initial fact
    | By (rule_index, premises) ->
        Derived { fact; rule_index; premises = List.map build premises }
  in
  if Fact_map.mem fact db.reasons then Some (build fact) else None
