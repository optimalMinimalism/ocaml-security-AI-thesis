# Call_graph

Richiede OCaml 5.x, dune e yojson. Con opam:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato atteso, equivalente come JSON, è in `expected.json`. Il modulo espone `Call_graph.analyze : Yojson.Basic.t -> Yojson.Basic.t`.

Gli archi sono rappresentati come coppie `[chiamante, chiamata]`; quelli esterni includono solo destinazioni prive di definizione. Le componenti sono ordinate per id; `component_order` è invece l'ordinamento richiesto con le componenti chiamate prima delle chiamanti. I cammini e gli insiemi delle funzioni comprendono solo funzioni definite. I nomi sono confrontati mediante l'ordinamento lessicografico standard di OCaml.
