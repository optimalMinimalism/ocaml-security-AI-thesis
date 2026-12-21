# Esempio SRT

Dipendenze: OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne.

```sh
dune exec ./main.exe
```

L'esempio interpreta due sottotitoli incorporati, li sposta indietro di 1500 ms e stampa il documento risultante. I timestamp usano millisecondi interi; le ore possono superare 99. In esportazione gli intervalli e le righe di testo non validi causano `Invalid_argument`.
