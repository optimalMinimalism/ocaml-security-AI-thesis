# Scaffale

Richiede OCaml 5.x, opam e Python 3 per il server di esempio.

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only
dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html dalla radice del progetto.

`main.ml` mostra il montaggio con quattro libri. L'API è `Scaffale.mount : Dom_html.element Js.t -> Scaffale.libro list -> unit`, usando `Js_of_ocaml`.

Ricerca e filtri si combinano; i riepiloghi riguardano sempre tutto lo scaffale. I titoli vengono ordinati senza distinzione di maiuscole, con identificatore crescente per le parità. La ricerca usa la conversione Unicode in minuscolo del browser. L'ordinamento per avanzamento usa la percentuale non arrotondata.

Le modifiche sono immediate per valori interi: i valori fuori intervallo vengono limitati agli estremi. Valori transitori vuoti o frazionari non modificano il modello e vengono ripristinati all'ultimo valore valido alla conferma. Se una modifica fa uscire un libro dal filtro attivo, il libro scompare dalla lista.

Lo stato è locale al montaggio e resta solo in memoria: ricaricando la pagina si riparte dai dati iniziali. Non vengono usati servizi esterni o archiviazione persistente.
