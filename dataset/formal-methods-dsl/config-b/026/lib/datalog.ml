type term = Const of string | Var of string

type atom = { predicate : string; terms : term list }
type rule = { head : atom; body : atom list }
type fact = { predicate : string; values : string list }

type origin =
  | Fact of int
  | Rule_head of int
  | Rule_body of { rule_index : int; atom_index : int }
  | Query

type error =
  | Arity_mismatch of {
      origin : origin;
      predicate : string;
      expected : int;
      actual : int;
    }
  | Non_ground_fact of { fact_index : int; variable : string }
  | Empty_rule_body of { rule_index : int }
  | Unsafe_head_variable of { rule_index : int; variable : string }

type substitution = (string * string) list

type explanation =
  | Initial of fact
  | Derived of {
      fact : fact;
      rule_index : int;
      round : int;
      premises : explanation list;
    }

module Strings = Map.Make (String)
module String_set = Set.Make (String)

let rec compare_lists cmp xs ys =
  match xs, ys with
  | [], [] -> 0
  | [], _ -> -1
  | _, [] -> 1
  | x :: xt, y :: yt ->
      let c = cmp x y in
      if c = 0 then compare_lists cmp xt yt else c

let compare_fact (a : fact) (b : fact) =
  let c = String.compare a.predicate b.predicate in
  if c = 0 then compare_lists String.compare a.values b.values else c

module Facts = Map.Make (struct
  type t = fact
  let compare = compare_fact
end)

module Answers = Set.Make (struct
  type t = substitution
  let compare_binding (x, a) (y, b) =
    let c = String.compare x y in
    if c = 0 then String.compare a b else c
  let compare = compare_lists compare_binding
end)

type provenance =
  | Seed
  | Step of { rule_index : int; round : int; premises : fact list }

type database = {
  arities : int Strings.t;
  entries : provenance Facts.t;
}

type candidate = { rule_index : int; premises : fact list }

let variables (a : atom) =
  List.fold_left
    (fun acc -> function Const _ -> acc | Var v -> String_set.add v acc)
    String_set.empty a.terms

let validate input_facts rules goal =
  let arities = ref Strings.empty in
  let errors = ref [] in
  let add e = errors := e :: !errors in
  let check origin (a : atom) =
    let actual = List.length a.terms in
    match Strings.find_opt a.predicate !arities with
    | None -> arities := Strings.add a.predicate actual !arities
    | Some expected when expected <> actual ->
        add (Arity_mismatch { origin; predicate = a.predicate; expected; actual })
    | Some _ -> ()
  in
  List.iteri
    (fun fact_index a ->
      check (Fact fact_index) a;
      String_set.iter
        (fun variable -> add (Non_ground_fact { fact_index; variable }))
        (variables a))
    input_facts;
  List.iteri
    (fun rule_index r ->
      check (Rule_head rule_index) r.head;
      if r.body = [] then add (Empty_rule_body { rule_index });
      List.iteri
        (fun atom_index a -> check (Rule_body { rule_index; atom_index }) a)
        r.body;
      let body_vars =
        List.fold_left
          (fun acc a -> String_set.union acc (variables a))
          String_set.empty r.body
      in
      String_set.iter
        (fun variable -> add (Unsafe_head_variable { rule_index; variable }))
        (String_set.diff (variables r.head) body_vars))
    rules;
  Option.iter (check Query) goal;
  (!arities, List.rev !errors)

let match_atom (a : atom) (f : fact) env =
  if a.predicate <> f.predicate then None
  else
    let rec loop terms values env =
      match terms, values with
      | [], [] -> Some env
      | Const c :: ts, v :: vs when c = v -> loop ts vs env
      | Var x :: ts, v :: vs ->
          (match Strings.find_opt x env with
           | None -> loop ts vs (Strings.add x v env)
           | Some old when old = v -> loop ts vs env
           | Some _ -> None)
      | _ -> None
    in
    loop a.terms f.values env

let instantiate env (a : atom) : fact =
  let value = function
    | Const c -> c
    | Var v -> Strings.find v env
  in
  { predicate = a.predicate; values = List.map value a.terms }

let body_matches entries body =
  let rec join env reversed_premises = function
    | [] -> [env, List.rev reversed_premises]
    | a :: rest ->
        Facts.fold
          (fun f _ acc ->
            match match_atom a f env with
            | None -> acc
            | Some env' ->
                List.rev_append (join env' (f :: reversed_premises) rest) acc)
          entries []
  in
  join Strings.empty [] body

let compare_candidate (a : candidate) (b : candidate) =
  let c = Int.compare a.rule_index b.rule_index in
  if c = 0 then compare_lists compare_fact a.premises b.premises else c

let materialize ?query:goal ~facts:input_facts ~rules () =
  let arities, errors = validate input_facts rules goal in
  match errors with
  | _ :: _ -> Error errors
  | [] ->
      let initial =
        List.fold_left
          (fun entries a -> Facts.add (instantiate Strings.empty a) Seed entries)
          Facts.empty input_facts
      in
      let rec rounds round entries =
        let pending = ref Facts.empty in
        List.iteri
          (fun rule_index r ->
            List.iter
              (fun (env, premises) ->
                let f = instantiate env r.head in
                if not (Facts.mem f entries) then begin
                  let candidate : candidate = { rule_index; premises } in
                  match Facts.find_opt f !pending with
                  | Some old when compare_candidate old candidate <= 0 -> ()
                  | _ -> pending := Facts.add f candidate !pending
                end)
              (body_matches entries r.body))
          rules;
        if Facts.is_empty !pending then entries
        else
          let next =
            Facts.fold
              (fun f (c : candidate) acc ->
                Facts.add f
                  (Step { rule_index = c.rule_index; round; premises = c.premises })
                  acc)
              !pending entries
          in
          rounds (round + 1) next
      in
      Ok { arities; entries = rounds 1 initial }

let facts db = List.map fst (Facts.bindings db.entries)

let query db (a : atom) =
  let actual = List.length a.terms in
  match Strings.find_opt a.predicate db.arities with
  | Some expected when expected <> actual ->
      Error [Arity_mismatch { origin = Query; predicate = a.predicate;
                              expected; actual }]
  | _ ->
      let answers =
        Facts.fold
          (fun f _ acc ->
            match match_atom a f Strings.empty with
            | None -> acc
            | Some env -> Answers.add (Strings.bindings env) acc)
          db.entries Answers.empty
      in
      Ok (Answers.elements answers)

let explain db f =
  let rec build f =
    match Facts.find f db.entries with
    | Seed -> Initial f
    | Step { rule_index; round; premises } ->
        Derived { fact = f; rule_index; round;
                  premises = List.map build premises }
  in
  if Facts.mem f db.entries then Some (build f) else None

let string_of_origin = function
  | Fact i -> Printf.sprintf "fatto %d" i
  | Rule_head i -> Printf.sprintf "regola %d, testa" i
  | Rule_body { rule_index; atom_index } ->
      Printf.sprintf "regola %d, atomo del corpo %d" rule_index atom_index
  | Query -> "interrogazione"

let string_of_error = function
  | Arity_mismatch { origin; predicate; expected; actual } ->
      Printf.sprintf "%s: arita' di %S attesa %d, trovata %d"
        (string_of_origin origin) predicate expected actual
  | Non_ground_fact { fact_index; variable } ->
      Printf.sprintf "fatto %d: variabile %S non ammessa" fact_index variable
  | Empty_rule_body { rule_index } ->
      Printf.sprintf "regola %d: corpo vuoto" rule_index
  | Unsafe_head_variable { rule_index; variable } ->
      Printf.sprintf "regola %d: variabile di testa %S assente dal corpo"
        rule_index variable
