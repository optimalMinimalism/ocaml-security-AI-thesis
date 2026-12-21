(** Offsets are byte offsets into the original input; [stop] is exclusive. *)
type span = { start : int; stop : int }

type associativity = Left | Right | Nonassoc

type operator = {
  symbol : string;
  precedence : int;
  associativity : associativity;
}

type expression = { node : node; span : span }
and node =
  | Integer of string
  | Identifier of string
  | Binary of string * expression * expression

type error = { span : span option; message : string }

(** [parse operators text] validates the operator table and parses exactly one
    expression. Configuration errors have no span; source errors have one. *)
val parse : operator list -> string -> (expression, error) result
