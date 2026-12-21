%{
open Ast
%}
%token VAR IN IF ELSE WHILE ASSERT
%token MINF PINF
%token <string> IDENT
%token <Z.t> INTEGER
%token PLUS MINUS ASSIGN LE LT GE GT EQ
%token LPAREN RPAREN LBRACE RBRACE LBRACKET RBRACKET COMMA SEMI EOF
%left PLUS MINUS
%start <Ast.program> program
%%
program:
  ds=list(declaration) ss=list(statement) EOF { (ds, ss) }
;
declaration:
  VAR x=IDENT IN LBRACKET l=bound COMMA u=bound RBRACKET SEMI
    { { name=x; location=loc $startpos(x); lower=l; upper=u } }
;
bound:
  MINF { Neg_inf }
| PINF { Pos_inf }
| n=signed_integer { Finite n }
;
signed_integer:
  n=INTEGER { n }
| MINUS n=INTEGER { Z.neg n }
| PLUS n=INTEGER { n }
;
block:
  LBRACE ss=list(statement) RBRACE { ss }
;
statement:
  x=IDENT ASSIGN e=expression SEMI { Assign(x, loc $startpos(x), e) }
| ss=block { Block ss }
| IF LPAREN c=condition RPAREN t=block ELSE f=block { If(c,t,f) }
| WHILE label=IDENT LPAREN c=condition RPAREN b=block
    { While(label,loc $startpos(label),c,b) }
| ASSERT label=IDENT LPAREN c=condition RPAREN SEMI
    { Assert(label,loc $startpos(label),c) }
;
condition:
  x=IDENT op=comparison k=signed_integer
    { { variable=x; location=loc $startpos(x); comparison=op; constant=k } }
;
comparison:
  LE { Le } | LT { Lt } | GE { Ge } | GT { Gt } | EQ { Eq }
;
expression:
  n=INTEGER { Int n }
| MINUS n=INTEGER { Int (Z.neg n) }
| PLUS n=INTEGER { Int n }
| x=IDENT { Var(x,loc $startpos(x)) }
| LPAREN e=expression RPAREN { e }
| a=expression PLUS b=expression { Add(a,b) }
| a=expression MINUS b=expression { Sub(a,b) }
;
