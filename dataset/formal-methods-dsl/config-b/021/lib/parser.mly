%{
open Ast
%}

%token <string> INTEGER IDENT
%token TRUE FALSE FUN LET IN IF THEN ELSE FST SND INL INR CASE OF
%token INT_T BOOL_T
%token LPAREN RPAREN LBRACKET RBRACKET COMMA COLON EQUAL ARROW BAR
%token STAR PLUS EOF

%start <Ast.term> main

%%

main:
  | e = expr; EOF { e }

expr:
  | FUN; LPAREN; x = IDENT; COLON; t = ty; RPAREN; ARROW; e = expr
      { make $startpos (Lambda (x, t, e)) }
  | LET; x = IDENT; EQUAL; a = expr; IN; b = expr
      { make $startpos (Let (x, a, b)) }
  | IF; c = expr; THEN; a = expr; ELSE; b = expr
      { make $startpos (If (c, a, b)) }
  | CASE; e = expr; OF; INL; x = IDENT; ARROW; a = expr;
    BAR; INR; y = IDENT; ARROW; b = expr
      { make $startpos (Case (e, x, a, y, b)) }
  | e = application { e }

application:
  | f = application; a = prefix { make f.pos (Apply (f, a)) }
  | e = prefix { e }

prefix:
  | FST; e = prefix { make $startpos (Fst e) }
  | SND; e = prefix { make $startpos (Snd e) }
  | INL; LBRACKET; t = ty; RBRACKET; e = prefix
      { make $startpos (Inl (t, e)) }
  | INR; LBRACKET; t = ty; RBRACKET; e = prefix
      { make $startpos (Inr (t, e)) }
  | e = atom { e }

atom:
  | n = INTEGER { make $startpos (Integer n) }
  | TRUE { make $startpos (Boolean true) }
  | FALSE { make $startpos (Boolean false) }
  | x = IDENT { make $startpos (Variable x) }
  | LPAREN; e = expr; RPAREN { e }
  | LPAREN; a = expr; COMMA; b = expr; RPAREN
      { make $startpos (Pair (a, b)) }

ty:
  | a = sum_ty; ARROW; b = ty { Arrow (a, b) }
  | t = sum_ty { t }

sum_ty:
  | a = sum_ty; PLUS; b = product_ty { Sum (a, b) }
  | t = product_ty { t }

product_ty:
  | a = product_ty; STAR; b = atomic_ty { Product (a, b) }
  | t = atomic_ty { t }

atomic_ty:
  | INT_T { Int }
  | BOOL_T { Bool }
  | LPAREN; t = ty; RPAREN { t }
