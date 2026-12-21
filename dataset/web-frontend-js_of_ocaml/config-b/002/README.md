# Photo_compare

Richiede OCaml 5.x, opam e Python 3 (solo per il server locale).

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install . --deps-only
dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html dalla radice del progetto. Il file JavaScript generato è `_build/default/main.bc.js`.

`main.ml` passa quattro fotografie e due album a `Photo_compare.mount`. Per integrare il modulo, includere `photo_compare.ml` e `photo_compare.mli` nel proprio eseguibile js_of_ocaml e chiamare `mount contenitore fotografie` dopo la creazione del contenitore DOM. Ogni identificativo deve essere univoco. Gli URL devono provenire da una sorgente affidabile; titoli e album sono inseriti come nodi di testo.

La ricerca confronta sottostringhe ignorando soltanto le differenze ASCII maiuscole/minuscole. Il filtro album usa una corrispondenza esatta. I filtri non modificano le posizioni selezionate. Una selezione duplicata o una terza selezione mostra un messaggio senza modificare il confronto. Dopo una rimozione viene riempita prima la posizione sinistra libera, altrimenti quella destra.

Verifica manuale: cercare `ALBA`, combinare con l'album Città per ottenere lo stato vuoto, azzerare i filtri, selezionare due immagini, tentare una terza selezione, cambiare filtro, scambiare le posizioni e rimuoverle singolarmente. Le miniature sono pulsanti utilizzabili anche da tastiera; i messaggi sono annunciati tramite una regione di stato accessibile.
