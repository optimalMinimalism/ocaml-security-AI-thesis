# Layout lexer

Dipendenze: OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne.

Eseguire `dune exec ./demo.exe` dalla directory del progetto. L'esempio analizza:

```text
outer:
  # commento
  inner:
    value 42
```

La stringa termina con un LF. I token attesi, con posizione riga:colonna, sono:

```text
1:1 WORD(outer)
1:6 COLON
1:7 NEWLINE
3:3 INDENT
3:3 WORD(inner)
3:8 COLON
3:9 NEWLINE
4:5 INDENT
4:5 WORD(value)
4:11 INT(42)
4:13 NEWLINE
5:1 DEDENT
5:1 DEDENT
5:1 EOF
```

NEWLINE usa la posizione del terminatore di riga, oppure quella di fine sorgente se il terminatore manca. Le tabulazioni sono vietate anche nei commenti.
