# Local_trash

Dipendenze: OCaml 5.x, dune >= 3.0, Unix (distribuito con OCaml), yojson (modulo Yojson.Basic).

```sh
opam install 'ocaml>=5.0' 'dune>=3.0' yojson
dune build
mkdir -p esempio
printf 'Documento di prova\n' > esempio/documento.txt
dune exec ./main.exe -- esempio/cestino esempio/documento.txt
```

L'esempio rimuove il documento, riapre il catalogo, stampa le voci ordinate e ripristina il documento nella posizione originale.

API aggiuntiva:

```ocaml
let ripristina_altrove trash id =
  Local_trash.restore trash ~destination:"recuperati/documento.txt" id

let elimina_definitivamente trash id =
  Local_trash.purge trash id
```

I risultati sono `Ok valore` oppure `Error errore`. `removed_at` è un timestamp Unix in secondi. Il catalogo `catalog.json` contiene metadati e contatore persistente; i contenuti sono conservati come `<id>.data`. Gli identificatori possono avere lacune, ma non vengono riutilizzati.

Usare una directory dedicata e fidata. Non modificare manualmente catalogo o contenuti. Non usare accessi concorrenti né vecchi handle dopo una riapertura. Il cestino e i percorsi gestiti devono risiedere sullo stesso filesystem. I link simbolici non sono accettati come file da rimuovere; anche un link simbolico pendente nella destinazione causa conflitto.

Il catalogo viene sostituito mediante rename atomico. Le operazioni tentano il rollback in caso di errore ordinario; non costituiscono transazioni resistenti a crash o interruzioni di alimentazione tra spostamento del contenuto e aggiornamento del catalogo. Eventuali errori di rollback richiedono verifica manuale. Le directory parent create durante un tentativo di ripristino non vengono eliminate se il tentativo fallisce.
