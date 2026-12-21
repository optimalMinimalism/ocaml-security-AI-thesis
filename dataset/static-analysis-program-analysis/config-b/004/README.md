# Navigatore di simboli

Richiede OCaml 5.x. Le sole dipendenze aggiuntive sono dune (>= 3.0) e yojson; il codice usa Yojson.Basic e la libreria standard.

## Compilazione ed esecuzione

In un ambiente con OCaml 5.x attivo:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso dell'esempio e in `expected.json`; spaziatura e interruzioni di riga possono differire.

## API e formato

```ocaml
let result = Call_graph.analyze input_json
```

`defined_edges` e `external_edges` sono elenchi di coppie `[chiamante, chiamata]`, ordinati prima per chiamante e poi per chiamata. Gli esterni sono terminali impliciti e non compaiono in raggiungibilita, componenti o cammini. Le chiamate duplicate vengono eliminate.

`reachable` e `unreachable` contengono solo definizioni. `components` e ordinato per id; ciascun id e il minimo nome dei membri. I membri sono ordinati. Le componenti includono anche le definizioni irraggiungibili. `component_order` mette le componenti chiamate prima delle chiamanti, scegliendo sempre il minimo id disponibile.

`shortest_paths` associa ogni definizione raggiungibile a un elenco dalla radice alla destinazione, estremi inclusi. Le chiavi sono ordinate. La BFS multiradice con radici e adiacenze ordinate sceglie il cammino lessicograficamente minimo tra quelli di lunghezza minima. Con radici vuote restituisce un oggetto vuoto e nessuna definizione raggiungibile.

Le componenti sono calcolate con Kosaraju iterativo. Anche la visita BFS e l'ordinamento del grafo delle componenti sono iterativi. Le strutture ordinate della libreria standard garantiscono risultati deterministici indipendenti dall'ordine dell'input. L'API solleva `Invalid_argument` per input non valido; l'eseguibile segnala gli errori su stderr e termina con codice non nullo.
