%{
open Ast
let make pos node = { pos; node }
%}

%token <int> INT
%token <string> IDENT
%token TRUE FALSE FUN LET IN IF THEN ELSE FST SND INL INR CASE OF
%token TYPE_INT TYPE_BOOL
%token LPAREN RPAREN LBRACKET RBRACKET COLON COMMA EQUAL ARROW BAR STAR PLUS
%token EOF
%start <Ast.expr> program
%%
program:
  | e=expr EOF { e }

expr:
  | FUN LPAREN x=IDENT COLON t=typ RPAREN ARROW e=expr
      { make $startpos (Fun (x, t, e)) }
  | LET x=IDENT EQUAL value=expr IN body=expr
      { make $startpos (Let (x, value, body)) }
  | IF cond=expr THEN yes=expr ELSE no=expr
      { make $startpos (If (cond, yes, no)) }
  | CASE subject=expr OF INL x=IDENT ARROW left=expr BAR INR y=IDENT ARROW right=expr
      { make $startpos (Case (subject, x, left, y, right)) }
  | e=application { e }

application:
  | e=prefix { e }
  | f=application arg=prefix { make $startpos (App (f, arg)) }

prefix:
  | FST e=prefix { make $startpos (Fst e) }
  | SND e=prefix { make $startpos (Snd e) }
  | INL LBRACKET t=typ RBRACKET e=prefix { make $startpos (Inl (t, e)) }
  | INR LBRACKET t=typ RBRACKET e=prefix { make $startpos (Inr (t, e)) }
  | e=atom { e }

atom:
  | n=INT { make $startpos (Int n) }
  | TRUE { make $startpos (Bool true) }
  | FALSE { make $startpos (Bool false) }
  | x=IDENT { make $startpos (Var x) }
  | LPAREN e=expr RPAREN { e }
  | LPAREN a=expr COMMA b=expr RPAREN { make $startpos (Pair (a, b)) }

typ:
  | a=sum_type ARROW b=typ { TArrow (a, b) }
  | t=sum_type { t }

sum_type:
  | a=sum_type PLUS b=product_type { TSum (a, b) }
  | t=product_type { t }

product_type:
  | a=product_type STAR b=atomic_type { TProduct (a, b) }
  | t=atomic_type { t }

atomic_type:
  | TYPE_INT { TInt }
  | TYPE_BOOL { TBool }
  | LPAREN t=typ RPAREN { t }
