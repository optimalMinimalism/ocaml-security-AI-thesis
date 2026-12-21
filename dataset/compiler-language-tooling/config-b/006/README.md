# Layout lexer

Dipendenze: OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./demo.exe
```

Il programma usa questo sorgente:

```text
root:
  # commento
  child 42
end
```

Sequenza attesa (`riga:colonna token`):

```text
1:1 WORD("root")
1:5 COLON
1:6 NEWLINE
3:3 INDENT
3:3 WORD("child")
3:9 INT("42")
3:11 NEWLINE
4:1 DEDENT
4:1 WORD("end")
4:4 NEWLINE
5:1 EOF
```

`NEWLINE` usa la posizione del terminatore di riga, oppure la posizione finale se il terminatore manca. Le tabulazioni sono vietate anche nei commenti. I caratteri diversi da LF e CRLF non sono interpretati come terminatori di riga.
