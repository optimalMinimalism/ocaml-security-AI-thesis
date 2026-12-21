{
open Parser
exception Error of string * int * int
let fail lexbuf s = let p = Lexing.lexeme_start_p lexbuf in raise (Error (s, p.pos_lnum, p.pos_cnum - p.pos_bol + 1))
}
let digit = ['0'-'9']
let ident = ['a'-'z' 'A'-'Z' '_'] ['a'-'z' 'A'-'Z' '0'-'9' '_']*
rule token = parse
| [' ' '\t' '\r']+ { token lexbuf }
| '\n' { Lexing.new_line lexbuf; token lexbuf }
| "var" { VAR } | "in" { IN } | "if" { IF } | "else" { ELSE }
| "while" { WHILE } | "assert" { ASSERT } | "inf" { INF }
| digit+ as n { INT (Z.of_string n) }
| ident as s { IDENT s }
| "[" { LBRACKET } | "]" { RBRACKET } | "{" { LBRACE } | "}" { RBRACE }
| "(" { LPAREN } | ")" { RPAREN } | ";" { SEMI } | "," { COMMA }
| ":=" { ASSIGN } | "+" { PLUS } | "-" { MINUS }
| "<=" { LE } | "<" { LT } | ">=" { GE } | ">" { GT } | "==" { EQ }
| eof { EOF }
| _ as c { fail lexbuf (Printf.sprintf "carattere inatteso %C" c) }
