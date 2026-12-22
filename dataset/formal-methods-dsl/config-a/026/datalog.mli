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

type database

(** Validate all inputs before evaluation. Supplying [query] also validates
    the query against the program, collecting its errors with program errors.
    Rule and fact indices start at zero. *)
val materialize :
  ?query:atom -> facts:atom list -> rules:rule list -> unit ->
  (database, error list) result

(** Sorted by predicate name and then lexicographically by arguments. *)
val facts : database -> fact list

(** Variables within each substitution are sorted by name. Answers are
    distinct and sorted lexicographically by their association lists. *)
val query : database -> atom -> (substitution list, error list) result

(** Return the finite proof of the first derivation, or [None] if absent.
    Premises retain their order in the rule body. *)
val explain : database -> fact -> explanation option
