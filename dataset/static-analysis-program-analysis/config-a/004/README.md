# Navigatore di simboli

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Le sole dipendenze aggiuntive sono `dune` e `yojson`; il codice usa `Yojson.Basic` e la libreria standard.

Con uno switch OCaml 5.x attivo:

```sh
opam install 'dune>=3.0' yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso è in `example.expected.json`; spaziatura e interruzioni di riga possono differire.

Uso come libreria:

```ocaml
let result = Call_graph.analyze (Yojson.Basic.from_file "example.json")
```

`defined_edges` e `external_edges` contengono coppie `[chiamante, chiamata]`, ordinate prima per chiamante e poi per chiamata. Le relazioni duplicate sono eliminate. I simboli esterni compaiono solo come destinazioni in `external_edges`: non appartengono a componenti, raggiungibilità o cammini.

`reachable` e `unreachable` partizionano tutte le funzioni definite. `components` comprende anche quelle non raggiungibili, con membri e componenti ordinati lessicograficamente. Una componente è ricorsiva se contiene più funzioni oppure un arco verso se stessa.

`component_order` elenca gli id delle componenti, ponendo ogni componente chiamata prima delle sue chiamanti. A ogni passo viene scelto il minimo id tra quelli disponibili. Gli archi interni a una componente non introducono dipendenze nell'ordinamento.

`shortest_paths` associa ogni funzione definita raggiungibile a un cammino minimo, estremi inclusi. Le chiavi sono ordinate lessicograficamente. Le sequenze dei cammini conservano l'ordine delle chiamate: a parità di lunghezza viene scelta la sequenza lessicograficamente minima. Con radici vuote, `reachable` e `shortest_paths` sono vuoti.

L'implementazione usa Kosaraju con pile esplicite per le componenti, Kahn con un insieme ordinato per l'ordinamento e una BFS multiradice con radici e successori ordinati per i cammini. La BFS memorizza i predecessori; le sequenze vengono ricostruite al termine. La dimensione complessiva dei cammini prodotti può essere quadratica nel numero di funzioni.
