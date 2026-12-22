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
  parameters : string list;
  body : typ;
}

type diagnostic_kind =
  | Unknown_alias
  | Wrong_arity of { expected : int; actual : int }
  | Undeclared_parameter
  | Cyclic_dependency of string list

type diagnostic = {
  name : string;
  chain : string list;
  kind : diagnostic_kind;
}

(** Validates every declaration and normalizes requests in their input order.

    Declaration diagnostics are grouped in declaration order. Local errors
    appear in preorder, visiting children from left to right. Each cyclic SCC
    contributes one closed representative path, reported at its earliest
    declaration, after that declaration's local errors. Otherwise valid
    declarations that depend on an invalid declaration report their first
    expansion error.

    Request parameters are free variables. Alias arguments are normalized
    eagerly, including arguments unused by the alias body. A request returns
    its first error. [chain] gives the context leading to the error;
    [Cyclic_dependency] additionally carries the representative closed cycle.

    Alias names must be unique and each parameter list must be distinct.
    These input invariants are assumed rather than diagnosed. *)
val normalize :
  declaration list -> typ list ->
  diagnostic list * (typ, diagnostic) result list
