{
open Parser

let keyword = function
  | "true" -> TRUE
  | "false" -> FALSE
  | "fun" -> FUN
  | "let" -> LET
  | "in" -> IN
  | "if" -> IF
  | "then" -> THEN
  | "else" -> ELSE
  | "fst" -> FST
  | "snd" -> SND
  | "inl" -> INL
  | "inr" -> INR
  | "case" -> CASE
  | "of" -> OF
  | "Int" -> INT_T
  | "Bool" -> BOOL_T
  | name -> IDENT name
}

let digit = ['0'-'9']
let initial = ['a'-'z' 'A'-'Z' '_']
let subsequent = ['a'-'z' 'A'-'Z' '0'-'9' '_' '\'']

rule token = parse
  | [' ' '\t' '\012']+ { token lexbuf }
  | "\r\n" { Lexing.new_line lexbuf; token lexbuf }
  | '\n' { Lexing.new_line lexbuf; token lexbuf }
  | '\r' { Lexing.new_line lexbuf; token lexbuf }
  | "->" { ARROW }
  | '-'? digit+ as n { INTEGER n }
  | initial subsequent* as name { keyword name }
  | '(' { LPAREN }
  | ')' { RPAREN }
  | '[' { LBRACKET }
  | ']' { RBRACKET }
  | ',' { COMMA }
  | ':' { COLON }
  | '=' { EQUAL }
  | '|' { BAR }
  | '*' { STAR }
  | '+' { PLUS }
  | eof { EOF }
  | _ { Diagnostic.raise_at (Lexing.lexeme_start_p lexbuf)
          "errore di sintassi: carattere non valido" }
