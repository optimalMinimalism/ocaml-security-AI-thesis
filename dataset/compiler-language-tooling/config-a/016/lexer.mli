type token_kind =
  | IDENT of string
  | INT of string
  | PLUS | MINUS | STAR | SLASH
  | LPAREN | RPAREN | LBRACE | RBRACE | COMMA | SEMICOLON
  | STRING_START | TEXT of string | INTERP_START | INTERP_END | STRING_END
  | EOF

type token = { kind : token_kind; start_offset : int; end_offset : int }
type diagnostic = { offset : int; reason : string }

(** Offsets are byte offsets. TEXT spans the original encoded source. *)
val lex : string -> token list * diagnostic option
