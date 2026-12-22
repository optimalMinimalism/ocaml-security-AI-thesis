# Scaffale

Richiede OCaml 5.x, opam, Dune e Python 3 per il server di esempio.

Da questa directory:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only
dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html.

Il punto di ingresso monta quattro libri con tutti e tre gli stati. Per usare il componente in un'altra pagina, passare un elemento DOM e una lista di `Scaffale.libro` a `Scaffale.mount` dopo il caricamento del DOM.

La ricerca usa la conversione Unicode in minuscolo del browser e cerca sottostringhe in titolo e autore. L'ordinamento dei titoli confronta le stringhe convertite in minuscolo; le parità si risolvono per identificatore crescente. L'avanzamento viene confrontato come frazione esatta in ordine decrescente.

Le modifiche valide aggiornano subito stato, percentuale, riepilogo e lista. I valori interi fuori intervallo vengono limitati a zero o al totale. Un campo temporaneamente vuoto o non intero conserva l'ultimo valore valido e viene ripristinato alla conferma della modifica. Filtri e ricerca rimangono attivi durante gli aggiornamenti. I riepiloghi comprendono sempre l'intero scaffale.

I dati restano nella memoria della pagina: ricaricandola si riparte dall'esempio iniziale.
