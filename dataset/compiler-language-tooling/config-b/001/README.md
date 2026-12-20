# Layout lexer

Richiede OCaml 5.x e dune >= 3.0. Nessuna libreria esterna oltre alla libreria standard.

```sh
opam install 'ocaml>=5.0' 'dune>=3.0'
dune build
dune exec ./demo.exe
```

Il modulo espone `Layout_lexer.lex : string -> (token list, error) result`.
Gli interi mantengono le cifre originali, senza limiti di conversione numerica.
I commenti ignorano il testo fino a fine riga; le tabulazioni restano vietate anche nei commenti. Fuori dai commenti sono ammessi solo i caratteri specificati. Un CR isolato non è un terminatore.

NEWLINE è posizionato immediatamente dopo il contenuto della riga (prima di LF o CRLF). Le righe ignorate non producono token. DEDENT finali ed EOF condividono la posizione immediatamente successiva al sorgente: dopo un terminatore finale è la colonna 1 della riga successiva.

## Esempio incluso

Il sorgente termina con LF:

```text
root:
  child:
    leaf 007
  # commento
  tail
end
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
3:5 WORD("leaf")
3:10 INT("007")
3:13 NEWLINE
5:3 DEDENT
5:3 WORD("tail")
5:7 NEWLINE
6:1 DEDENT
6:1 WORD("end")
6:4 NEWLINE
7:1 EOF
```
