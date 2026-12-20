# Layout_lexer

Richiede OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard; Dune serve per compilare.

Compilazione ed esecuzione:

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune build
dune exec ./demo.exe
```

L'interfaccia pubblica è `Layout_lexer.lex : string -> (token list, error) result`. Gli interi mantengono il testo originale, inclusi eventuali zeri iniziali. Le colonne contano i byte del sorgente; l'alfabeto dei token ordinari è ASCII.

Gli spazi iniziali determinano il rientro. Righe vuote e righe di solo commento non modificano la pila. Le tabulazioni sono vietate ovunque, anche nei commenti. Il resto del contenuto di un commento viene ignorato. Un CR è parte del terminatore soltanto quando precede LF.

NEWLINE usa la posizione del terminatore (del CR per CRLF), oppure la posizione successiva all'ultimo carattere della riga se manca il terminatore. INDENT e DEDENT ordinari usano la posizione del primo token della riga. DEDENT finali ed EOF usano la posizione successiva all'ultimo carattere del sorgente: dopo un terminatore questa è la colonna 1 della riga seguente. Il sorgente vuoto produce soltanto EOF a 1:1.

Esempio incorporato in `demo.ml` (con LF finale):

```text
root:
  child:
    42
  # commento
  tail
```

Output atteso:

```text
1:1 WORD("root")
1:5 COLON
1:6 NEWLINE
2:3 INDENT
2:3 WORD("child")
2:8 COLON
2:9 NEWLINE
3:5 INDENT
3:5 INT("42")
3:7 NEWLINE
5:3 DEDENT
5:3 WORD("tail")
5:7 NEWLINE
6:1 DEDENT
6:1 EOF
```
