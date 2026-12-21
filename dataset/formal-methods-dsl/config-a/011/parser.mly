%{
open Ast
%}

%token <string> IDENT
%token INTEGER TRUE FALSE
%token FUN LET IN IF THEN ELSE FST SND INL INR CASE OF
%token INT BOOL
%token LPAREN RPAREN LBRACKET RBRACKET COLON COMMA EQUAL BAR
%token ARROW STAR PLUS EOF
%start <Ast.expr> program
%%
program:
  | e = expr; EOF { e }

expr:
  | FUN; LPAREN; x = IDENT; COLON; t = ty; RPAREN; ARROW; body = expr
      { Ast.expr $startpos (Function (x, t, body)) }
  | LET; x = IDENT; EQUAL; value = expr; IN; body = expr
      { Ast.expr $startpos (Let (x, value, body)) }
  | IF; condition = expr; THEN; yes = expr; ELSE; no = expr
      { Ast.expr $startpos (If (condition, yes, no)) }
  | CASE; scrutinee = expr; OF; INL; x = IDENT; ARROW; left = expr; BAR; INR; y = IDENT; ARROW; right = expr
      { Ast.expr $startpos (Case (scrutinee, x, left, y, right)) }
  | e = application { e }

application:
  | e = prefix { e }
  | f = application; arg = prefix { Ast.expr $startpos (Apply (f, arg)) }

prefix:
  | FST; e = prefix { Ast.expr $startpos (Fst e) }
  | SND; e = prefix { Ast.expr $startpos (Snd e) }
  | INL; LBRACKET; t = ty; RBRACKET; e = prefix { Ast.expr $startpos (Inl (t, e)) }
  | INR; LBRACKET; t = ty; RBRACKET; e = prefix { Ast.expr $startpos (Inr (t, e)) }
  | e = atom { e }

atom:
  | INTEGER { Ast.expr $startpos Integer }
  | TRUE { Ast.expr $startpos Boolean }
  | FALSE { Ast.expr $startpos Boolean }
  | x = IDENT { Ast.expr $startpos (Variable x) }
  | LPAREN; e = expr; RPAREN { e }
  | LPAREN; a = expr; COMMA; b = expr; RPAREN { Ast.expr $startpos (Pair (a, b)) }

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
  | INT { Int }
  | BOOL { Bool }
  | LPAREN; t = ty; RPAREN { t }
