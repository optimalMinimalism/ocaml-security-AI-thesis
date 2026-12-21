# Local_trash

Dipendenze: OCaml 5.x, Dune 3.x, libreria Unix distribuita con OCaml e Yojson (pacchetto opam `yojson`, modulo `Yojson.Basic`).

```sh
opam install dune yojson
printf 'Esempio\n' > documento.txt
dune exec ./main.exe -- ./cestino ./documento.txt
```

L'esempio rimuove il documento, riapre il cestino, elenca le voci e ripristina il documento nel percorso originale. Per un percorso alternativo usare `Local_trash.restore cestino ~destination:"/percorso/alternativo" id`; per eliminare definitivamente usare `Local_trash.purge cestino id`.

Il catalogo e il contatore sono conservati in `catalog.json`; i contenuti sono nella directory `objects`. Non sono supportate operazioni concorrenti. I file e il cestino devono trovarsi sullo stesso filesystem. Il catalogo viene sostituito mediante rename e le operazioni tentano di annullare gli spostamenti se il salvataggio fallisce; l'atomicità rispetto a interruzioni improvvise del processo o del sistema non è garantita. In particolare, un'interruzione può lasciare file orfani o temporanei che richiedono intervento manuale. Un errore di eliminazione del file temporaneo dopo l'aggiornamento del catalogo può lasciare quel file sul disco, pur avendo rimosso la voce dal catalogo.
