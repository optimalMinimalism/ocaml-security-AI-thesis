(** All offsets are zero-based byte offsets into the original source.
    Token intervals are half-open: [start_offset, end_offset). *)
type token_kind =
  | IDENT of string
  | INT of string
  | PLUS | MINUS | STAR | SLASH
  | LPAREN | RPAREN | LBRACE | RBRACE | COMMA | SEMICOLON
  | STRING_START
  | TEXT of string
  | INTERP_START
  | INTERP_END
  | STRING_END
  | EOF

type token = {
  kind : token_kind;
  start_offset : int;
  end_offset : int;
}

type diagnostic = {
  offset : int;
  reason : string;
}

(** Returns tokens in source order. EOF is emitted only on success.
    On failure, returns the valid token prefix and the first diagnostic.
    TEXT carries decoded text, but its interval covers the original bytes.
    Incomplete strings/interpolations are reported at their opening delimiter. *)
val lex : string -> token list * diagnostic option
