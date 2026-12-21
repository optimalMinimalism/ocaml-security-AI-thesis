%{
open Syntax
%}

%token <string> INTEGER IDENT
%token TRUE FALSE
%token INT BOOL
%token FUN LET IN IF THEN ELSE
%token FST SND INL INR CASE OF
%token LPAREN RPAREN LBRACKET RBRACKET
%token COLON COMMA EQUAL ARROW STAR PLUS BAR
%token EOF

%start <Syntax.term> main

%%

main:
  | e = expr; EOF { e }

expr:
  | FUN; LPAREN; x = IDENT; COLON; t = ty; RPAREN; ARROW; e = expr
      { make $startpos (Function (x, t, e)) }
  | LET; x = IDENT; EQUAL; a = expr; IN; b = expr
      { make $startpos (Let (x, a, b)) }
  | IF; c = expr; THEN; a = expr; ELSE; b = expr
      { make $startpos (If (c, a, b)) }
  | CASE; e = expr; OF; INL; x = IDENT; ARROW; a = expr;
    BAR; INR; y = IDENT; ARROW; b = expr
      { make $startpos (Case (e, x, a, y, b)) }
  | e = application { e }

application:
  | e = prefix { e }
  | f = application; a = prefix { make $startpos (Apply (f, a)) }

prefix:
  | e = atom { e }
  | FST; e = prefix { make $startpos (First e) }
  | SND; e = prefix { make $startpos (Second e) }
  | INL; LBRACKET; t = ty; RBRACKET; e = prefix
      { make $startpos (Inject_left (t, e)) }
  | INR; LBRACKET; t = ty; RBRACKET; e = prefix
      { make $startpos (Inject_right (t, e)) }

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
  | a = product_ty; STAR; b = atom_ty { Product (a, b) }
  | t = atom_ty { t }

atom_ty:
  | INT { Int }
  | BOOL { Bool }
  | LPAREN; t = ty; RPAREN { t }
