%{
open Ast
let loc p = (p.Lexing.pos_lnum, p.Lexing.pos_cnum - p.Lexing.pos_bol + 1)
%}
%token VAR IN IF ELSE WHILE ASSERT INF
%token <string> IDENT
%token <Z.t> INT
%token LBRACKET RBRACKET LBRACE RBRACE LPAREN RPAREN SEMI COMMA ASSIGN
%token PLUS MINUS LE LT GE GT EQ EOF
%left PLUS MINUS
%start <Ast.program> program
%%
program: ds=list(decl) ss=list(stmt) EOF { (ds, ss) }
decl: VAR x=IDENT IN LBRACKET a=bound COMMA b=bound RBRACKET SEMI { (x, loc $startpos(x), a, b) }
bound:
| MINUS INF { Neg_inf }
| PLUS INF { Pos_inf }
| n=signed_int { Finite n }
signed_int:
| n=INT { n }
| MINUS n=INT { Z.neg n }
| PLUS n=INT { n }
stmt:
| x=IDENT ASSIGN e=expr SEMI { Assign (x, loc $startpos(x), e) }
| LBRACE ss=list(stmt) RBRACE { Block ss }
| IF LPAREN c=cond RPAREN a=stmt_block ELSE b=stmt_block { If (c,a,b) }
| WHILE l=IDENT LPAREN c=cond RPAREN b=stmt_block { While (l,loc $startpos(l),c,b) }
| ASSERT l=IDENT LPAREN c=cond RPAREN SEMI { Assert (l,loc $startpos(l),c) }
stmt_block: LBRACE ss=list(stmt) RBRACE { Block ss }
cond: x=IDENT o=operator n=signed_int { (x,loc $startpos(x),o,n) }
operator:
| LE { Le } | LT { Lt } | GE { Ge } | GT { Gt } | EQ { Eq }
expr:
| n=INT { Const n }
| MINUS n=INT { Const (Z.neg n) }
| x=IDENT { Var (x,loc $startpos(x)) }
| LPAREN e=expr RPAREN { e }
| a=expr PLUS b=expr { Add (a,b) }
| a=expr MINUS b=expr { Sub (a,b) }
