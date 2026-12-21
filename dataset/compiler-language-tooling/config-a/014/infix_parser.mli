type associativity = Left | Right | Nonassoc

type operator = {
  symbol : string;
  precedence : int;
  associativity : associativity;
}

type span = { start : int; stop : int }

type ast = { node : node; span : span }
and node =
  | Integer of string
  | Identifier of string
  | Binary of string * ast * ast

type error = { span : span option; description : string }

val parse : operator list -> string -> (ast, error) result
