{
open Parser
exception Error of string * Lexing.position
let keyword = function
  | "var" -> VAR | "in" -> IN | "if" -> IF | "else" -> ELSE
  | "while" -> WHILE | "assert" -> ASSERT | "inf" -> INF
  | s -> IDENT s
}
let digit = ['0'-'9']
let ident = ['a'-'z' 'A'-'Z' '_']['a'-'z' 'A'-'Z' '0'-'9' '_']*
rule token = parse
  | [' ' '\t' '\r']+ { token lexbuf }
  | '\n' { Lexing.new_line lexbuf; token lexbuf }
  | digit+ as n { INT (Z.of_string n) }
  | ident as s { keyword s }
  | '[' { LBRACKET } | ']' { RBRACKET }
  | '{' { LBRACE } | '}' { RBRACE }
  | '(' { LPAREN } | ')' { RPAREN }
  | ',' { COMMA } | ';' { SEMI }
  | ":=" { ASSIGN } | '+' { PLUS } | '-' { MINUS }
  | "<=" { LE } | '<' { LT } | ">=" { GE } | '>' { GT } | "==" { EQ }
  | eof { EOF }
  | _ as c { raise (Error (Printf.sprintf "carattere inatteso %C" c, Lexing.lexeme_start_p lexbuf)) }
