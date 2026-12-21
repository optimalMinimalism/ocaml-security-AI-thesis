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

type database

val materialize : atom list -> rule list -> atom -> (database, error list) result
val facts : database -> fact list
val query : database -> atom -> (substitution list, error list) result
val explain : database -> fact -> explanation option
