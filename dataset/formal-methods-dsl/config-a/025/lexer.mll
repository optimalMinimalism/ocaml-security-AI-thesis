{
open Parser
exception Error of Ast.loc * string
let fail lexbuf message = raise (Error (Ast.loc (Lexing.lexeme_start_p lexbuf), message))
}
let digit = ['0'-'9']
let ident = ['a'-'z' 'A'-'Z' '_']['a'-'z' 'A'-'Z' '0'-'9' '_']*
rule token = parse
  | [' ' '\t' '\r']+ { token lexbuf }
  | '\n' { Lexing.new_line lexbuf; token lexbuf }
  | "var" { VAR } | "in" { IN }
  | "if" { IF } | "else" { ELSE }
  | "while" { WHILE } | "assert" { ASSERT }
  | "-inf" { MINF } | "+inf" { PINF }
  | ":=" { ASSIGN }
  | "<=" { LE } | "<" { LT } | ">=" { GE } | ">" { GT } | "==" { EQ }
  | '+' { PLUS } | '-' { MINUS }
  | '(' { LPAREN } | ')' { RPAREN }
  | '{' { LBRACE } | '}' { RBRACE }
  | '[' { LBRACKET } | ']' { RBRACKET }
  | ',' { COMMA } | ';' { SEMI }
  | digit+ as n { INTEGER (Z.of_string n) }
  | ident as s { IDENT s }
  | eof { EOF }
  | _ { fail lexbuf ("carattere inatteso: " ^ Lexing.lexeme lexbuf) }
