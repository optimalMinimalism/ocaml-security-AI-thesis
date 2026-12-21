type token_kind =
  | IDENT of string
  | INT of string
  | PLUS | MINUS | STAR | SLASH
  | LPAREN | RPAREN | LBRACE | RBRACE | COMMA | SEMICOLON
  | STRING_START | TEXT of string | INTERP_START | INTERP_END | STRING_END
  | EOF

type token = { kind : token_kind; start_offset : int; end_offset : int }
type diagnostic = { offset : int; message : string }

(** [lex source] returns tokens up to the first lexical error and an optional
    diagnostic. Offsets are byte offsets, and token intervals are half-open.
    On success, the final token is EOF. For incomplete structures, the
    diagnostic offset identifies the opening delimiter. *)
val lex : string -> token list * diagnostic option
