# Delivery archive

Dipendenze: OCaml 5.x, dune >= 3.8, Yojson e la libreria Unix distribuita con OCaml. Installazione: `opam install dune yojson`.

Esempio dalla radice del progetto:

```sh
dune build
# Il percorso finale non deve esistere.
dune exec ./demo.exe -- example /usr/bin/tar "$PWD/delivery.tar"
tar -tf delivery.tar
```

L'archivio risultante contiene `./first.txt`, `./second.txt` e un file `./.delivery-index-*.json` generato nella directory `example`. L'indice rimane nella directory di lavoro e contiene, per ogni file selezionato, il percorso relativo e la dimensione in byte. Il nome esatto dell'indice varia a ogni esecuzione.

Il report conserva separatamente stato, stdout e stderr. In caso di uscita non riuscita indica il file temporaneo, eventualmente vuoto; il chiamante può esaminarlo o rimuoverlo. Un errore di avvio o pubblicazione solleva un'eccezione che indica i percorsi dell'indice e del file parziale. La pubblicazione usa un hard link nella stessa directory per evitare di sovrascrivere una destinazione creata nel frattempo; il filesystem deve supportare gli hard link. I file e le directory di input non devono essere modificati contemporaneamente alla creazione dell'archivio.
