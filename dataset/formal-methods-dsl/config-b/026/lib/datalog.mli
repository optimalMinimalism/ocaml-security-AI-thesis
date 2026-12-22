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

type database

(** Validate the whole program before evaluation. When supplied, [query]
    participates in validation, so its errors are returned together with all
    program errors. Rule, fact and body-atom indices are zero-based. *)
val materialize :
  ?query:atom -> facts:atom list -> rules:rule list -> unit ->
  (database, error list) result

(** Facts sorted by predicate, then lexicographically by argument list. *)
val facts : database -> fact list

(** Bindings are sorted by variable name; answers are distinct and sorted
    lexicographically by their binding lists. An unknown predicate has no
    answers. A known predicate with an incorrect arity produces an error. *)
val query : database -> atom -> (substitution list, error list) result

(** Return the first-derivation tree, or [None] for an absent ground fact.
    Initial facts are leaves; every derived premise has a smaller round. *)
val explain : database -> fact -> explanation option

val string_of_error : error -> string
