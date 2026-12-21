{
open Parser
open Ast

let keyword = function
  | "true" -> TRUE | "false" -> FALSE
  | "fun" -> FUN | "let" -> LET | "in" -> IN
  | "if" -> IF | "then" -> THEN | "else" -> ELSE
  | "fst" -> FST | "snd" -> SND
  | "inl" -> INL | "inr" -> INR | "case" -> CASE | "of" -> OF
  | "Int" -> TYPE_INT | "Bool" -> TYPE_BOOL
  | s -> IDENT s
}

let digit = ['0'-'9']
let ident_start = ['a'-'z' 'A'-'Z' '_']
let ident_char = ['a'-'z' 'A'-'Z' '0'-'9' '_' '\'']

rule token = parse
  | [' ' '\t' '\r']+ { token lexbuf }
  | '\n' { Lexing.new_line lexbuf; token lexbuf }
  | '-'? digit+ as n {
      try INT (int_of_string n)
      with Failure _ -> raise (Error (Lexing.lexeme_start_p lexbuf, "intero fuori intervallo"))
    }
  | ident_start ident_char* as s { keyword s }
  | "->" { ARROW }
  | '(' { LPAREN } | ')' { RPAREN }
  | '[' { LBRACKET } | ']' { RBRACKET }
  | ':' { COLON } | ',' { COMMA } | '=' { EQUAL }
  | '|' { BAR } | '*' { STAR } | '+' { PLUS }
  | eof { EOF }
  | _ as c { raise (Error (Lexing.lexeme_start_p lexbuf, Printf.sprintf "carattere inatteso %C" c)) }
