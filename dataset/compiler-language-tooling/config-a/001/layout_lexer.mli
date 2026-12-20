type position = { line : int; column : int }

type kind =
  | WORD of string
  | INT of string
  | COLON
  | NEWLINE
  | INDENT
  | DEDENT
  | EOF

type token = { kind : kind; position : position }
type error = { position : position; message : string }

val lex : string -> (token list, error) result
