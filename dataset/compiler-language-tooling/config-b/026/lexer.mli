type token_kind =
  | IDENT of string
  | INT of string
  | PLUS | MINUS | STAR | SLASH
  | LPAREN | RPAREN | LBRACE | RBRACE | COMMA | SEMICOLON
  | STRING_START | TEXT of string | INTERP_START | INTERP_END | STRING_END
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

(** Intervalli semiaperti in byte. TEXT contiene il testo decodificato,
    ma il suo intervallo copre i byte originali. EOF compare solo in caso
    di successo e ha intervallo [lunghezza, lunghezza).
    In caso di errore viene restituito il prefisso valido dei token.
    Gli errori di escape indicano la barra inversa; le strutture incomplete
    indicano il delimitatore iniziale della struttura aperta più interna.
    Le graffe nel codice esterno alle interpolazioni non sono bilanciate
    dal lexer: il loro controllo spetta al parser. *)
val lex : string -> token list * diagnostic option
