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

type database

(** Validates facts, rules, and the supplied query together, then computes the
    least fixed point. Indices start at zero. *)
val materialize : atom list -> rule list -> atom -> (database, error list) result

(** Returns the materialized facts in lexicographic order. *)
val facts : database -> fact list

(** Validates and evaluates a single-atom query. Bindings and answers are
    lexicographically ordered. *)
val query : database -> atom -> (substitution list, error list) result

(** Returns a finite derivation tree, or [None] if the fact is absent. *)
val explain : database -> fact -> explanation option
