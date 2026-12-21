# Local_trash

Dipendenze: OCaml 5.x, dune 3.x, Unix (distribuito con OCaml) e Yojson (`opam install dune yojson`).

Esempio minimo:

```sh
printf 'Documento di prova\n' > documento.txt
dune exec ./main.exe -- ./cestino ./documento.txt
```

Il programma rimuove il documento, riapre il cestino, elenca le voci e ripristina il documento nel percorso originale. La data `removed_at` è espressa in secondi Unix. Le operazioni non sono progettate per accessi concorrenti; errori di I/O o interruzioni durante un'operazione possono richiedere un intervento manuale sui file del cestino.
