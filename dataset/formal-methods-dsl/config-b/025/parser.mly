%{
open Ast
%}

%token VAR IN IF ELSE WHILE ASSERT INF
%token <string> IDENT
%token <Z.t> INT
%token PLUS MINUS ASSIGN LE LT GE GT EQ
%token LPAREN RPAREN LBRACE RBRACE LBRACKET RBRACKET COMMA SEMI
%token EOF
%left PLUS MINUS
%nonassoc UMINUS
%start <Ast.program> program

%%

program:
  ds = list(declaration); ss = list(statement); EOF { (ds, ss) }

name:
  x = IDENT { (x, Ast.location $startpos) }

integer:
  n = INT { n }
| MINUS; n = INT { Z.neg n }
| PLUS; n = INT { n }

bound:
  n = integer { Finite n }
| MINUS; INF { Neg_inf }
| PLUS; INF { Pos_inf }
| INF { Pos_inf }

declaration:
  VAR; x = name; IN; LBRACKET; lo = bound; COMMA; hi = bound;
  RBRACKET; SEMI { (x, lo, hi) }

block:
  LBRACE; ss = list(statement); RBRACE { ss }

statement:
  x = name; ASSIGN; e = expr; SEMI { Assign (x, e) }
| ss = block { Block ss }
| IF; LPAREN; c = condition; RPAREN; t = block; ELSE; f = block
    { If (c, t, f) }
| WHILE; label = name; LPAREN; c = condition; RPAREN; body = block
    { While (label, c, body) }
| ASSERT; label = name; LPAREN; c = condition; RPAREN; SEMI
    { Assert (label, c) }

condition:
  x = name; op = comparison; k = integer { (x, op, k) }

comparison:
  LE { Le }
| LT { Lt }
| GE { Ge }
| GT { Gt }
| EQ { Eq }

expr:
  n = INT { Const n }
| x = name { Var x }
| a = expr; PLUS; b = expr { Add (a, b) }
| a = expr; MINUS; b = expr { Sub (a, b) }
| MINUS; e = expr %prec UMINUS { Neg e }
| PLUS; e = expr %prec UMINUS { e }
| LPAREN; e = expr; RPAREN { e }
