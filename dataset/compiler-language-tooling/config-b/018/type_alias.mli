type typ =
  | Int
  | Bool
  | Param of string
  | Product of typ list
  | List of typ
  | Arrow of typ * typ
  | Alias of string * typ list

type declaration = {
  name : string;
  params : string list;
  body : typ;
}

type diagnostic_kind =
  | Unknown_alias
  | Arity_mismatch of { expected : int; actual : int }
  | Undeclared_parameter
  | Cyclic_alias of string list

type diagnostic = {
  kind : diagnostic_kind;
  name : string;
  chain : string list;
}

(** [normalize declarations types] returns declaration diagnostics and one
    result for each requested type, in input order. Alias names must be unique
    and each declaration's parameters must be distinct.

    Declaration diagnostics are ordered by declaration, then by a left-to-right
    preorder traversal of its body. A representative cycle diagnostic is placed
    after the local diagnostics of the first declaration in its component.
    A cycle path is closed, and follows syntactic alias references, including
    references inside arguments. The first local error is reported if expansion
    reaches a declaration with multiple local errors; local errors take priority
    over cycle errors. Chains include the aliases traversed and, for an unknown
    name or arity error, the referenced name. For an undeclared parameter the
    chain ends at its declaring alias; [name] identifies the parameter. For a
    cycle, the chain ends at the member reached and [Cyclic_alias] carries the
    representative closed path. Free parameters in requested types are retained.
*)
val normalize : declaration list -> typ list ->
  diagnostic list * (typ, diagnostic) result list
