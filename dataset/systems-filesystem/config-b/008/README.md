# scaffold

Dipendenze: OCaml 5.x, dune >= 3.8, yojson e unix. Con opam: `opam install dune yojson`.

Compilazione: `dune build`. Esecuzione:

```sh
dune exec ./scaffold.exe -- example/manifest.json output skip example/variables.json
```

La destinazione deve avere una directory genitrice già esistente. `overwrite` sostituisce i file regolari esistenti; `skip` li lascia invariati. I percorsi di destinazione non possono essere assoluti o contenere componenti `..`; i collegamenti simbolici nei percorsi di destinazione sono rifiutati. La destinazione stessa deve essere una directory effettiva, non un collegamento simbolico. Gli errori sono emessi come JSON su stdout con codice di uscita 1 e riepilogo del lavoro completato; un'operazione di scrittura fallita può lasciare un file parziale. Il programma è destinato a directory non modificate contemporaneamente da altri processi.

Con l'esempio, la struttura è:

```text
output/
├── docs/                 (vuota)
└── hello.txt             (contiene: Ciao, Ada!)
```

Il riepilogo è `{"created":["hello.txt"],"overwritten":[],"skipped":[],"directories_created":["docs"]}`. La directory radice di destinazione non è inclusa in `directories_created`.
