{
open Parser

let keyword = function
  | "var" -> VAR
  | "in" -> IN
  | "if" -> IF
  | "else" -> ELSE
  | "while" -> WHILE
  | "assert" -> ASSERT
  | "inf" -> INF
  | s -> IDENT s

let fail lexbuf message =
  Ast.error (Ast.location (Lexing.lexeme_start_p lexbuf)) message
}

let digit = ['0'-'9']
let initial = ['a'-'z' 'A'-'Z' '_']
let subsequent = ['a'-'z' 'A'-'Z' '0'-'9' '_']

rule token = parse
  | [' ' '\t' '\r']+ { token lexbuf }
  | '\n' { Lexing.new_line lexbuf; token lexbuf }
  | "//" [^ '\n']* { token lexbuf }
  | "/*" { comment lexbuf; token lexbuf }
  | initial subsequent* { keyword (Lexing.lexeme lexbuf) }
  | digit+ { INT (Z.of_string (Lexing.lexeme lexbuf)) }
  | ":=" { ASSIGN }
  | "<=" { LE }
  | ">=" { GE }
  | "==" { EQ }
  | '<' { LT }
  | '>' { GT }
  | '+' { PLUS }
  | '-' { MINUS }
  | '(' { LPAREN }
  | ')' { RPAREN }
  | '{' { LBRACE }
  | '}' { RBRACE }
  | '[' { LBRACKET }
  | ']' { RBRACKET }
  | ',' { COMMA }
  | ';' { SEMI }
  | eof { EOF }
  | _ { fail lexbuf ("carattere inatteso: " ^ Lexing.lexeme lexbuf) }

and comment = parse
  | "*/" { () }
  | '\n' { Lexing.new_line lexbuf; comment lexbuf }
  | eof { fail lexbuf "commento non terminato" }
  | _ { comment lexbuf }
