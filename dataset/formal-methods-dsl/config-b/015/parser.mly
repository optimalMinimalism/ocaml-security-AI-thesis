%{
open Ast
let loc p = { line = p.Lexing.pos_lnum; column = p.Lexing.pos_cnum - p.Lexing.pos_bol + 1 }
%}
%token VAR IN IF ELSE WHILE ASSERT INF
%token <string> IDENT
%token <Z.t> INT
%token LBRACKET RBRACKET LBRACE RBRACE LPAREN RPAREN COMMA SEMI
%token ASSIGN PLUS MINUS LE LT GE GT EQ EOF
%left PLUS MINUS
%start <Ast.program> program
%%
program:
  ds=list(declaration) ss=list(statement) EOF { { declarations = ds; statements = ss } }
declaration:
  VAR n=IDENT IN LBRACKET l=bound COMMA u=bound RBRACKET SEMI
    { { name = n; location = loc $startpos(n); lower = l; upper = u } }
bound:
  MINUS INF { Neg_inf }
| PLUS INF { Pos_inf }
| n=signed_int { Finite n }
signed_int:
  n=INT { n }
| MINUS n=INT { Z.neg n }
| PLUS n=INT { n }
statement:
  n=IDENT ASSIGN e=expr SEMI { Assign (n, loc $startpos(n), e) }
| LBRACE ss=list(statement) RBRACE { Block ss }
| IF LPAREN c=condition RPAREN LBRACE t=list(statement) RBRACE ELSE LBRACE f=list(statement) RBRACE { If (c,t,f) }
| WHILE n=IDENT LPAREN c=condition RPAREN LBRACE b=list(statement) RBRACE { While (n, loc $startpos(n), c, b) }
| ASSERT n=IDENT LPAREN c=condition RPAREN SEMI { Assert (n, loc $startpos(n), c) }
condition:
  n=IDENT op=comparison k=signed_int { { variable = n; location = loc $startpos(n); op; constant = k } }
comparison:
  LE { Le } | LT { Lt } | GE { Ge } | GT { Gt } | EQ { Eq }
expr:
  n=INT { Const n }
| n=IDENT { Var (n, loc $startpos(n)) }
| MINUS n=INT { Const (Z.neg n) }
| PLUS n=INT { Const n }
| LPAREN e=expr RPAREN { e }
| a=expr PLUS b=expr { Add (a,b) }
| a=expr MINUS b=expr { Sub (a,b) }
