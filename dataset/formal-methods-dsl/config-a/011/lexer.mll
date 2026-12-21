{
open Parser
exception Error of Ast.position * string
let fail lexbuf message = raise (Error (Ast.position (Lexing.lexeme_start_p lexbuf), message))
let keyword = function
  | "fun" -> FUN | "let" -> LET | "in" -> IN
  | "if" -> IF | "then" -> THEN | "else" -> ELSE
  | "fst" -> FST | "snd" -> SND | "inl" -> INL | "inr" -> INR
  | "case" -> CASE | "of" -> OF
  | "true" -> TRUE | "false" -> FALSE
  | "Int" -> INT | "Bool" -> BOOL
  | s -> IDENT s
}
let digit = ['0'-'9']
let ident = ['a'-'z' 'A'-'Z' '_'] ['a'-'z' 'A'-'Z' '0'-'9' '_' '\'']*
rule token = parse
  | [' ' '\t' '\012']+ { token lexbuf }
  | "\r\n" { Lexing.new_line lexbuf; token lexbuf }
  | '\n' | '\r' { Lexing.new_line lexbuf; token lexbuf }
  | '-'? digit+ { INTEGER }
  | ident as s { keyword s }
  | "->" { ARROW }
  | '(' { LPAREN } | ')' { RPAREN }
  | '[' { LBRACKET } | ']' { RBRACKET }
  | ':' { COLON } | ',' { COMMA } | '=' { EQUAL }
  | '|' { BAR } | '*' { STAR } | '+' { PLUS }
  | eof { EOF }
  | _ { fail lexbuf "carattere non valido" }
