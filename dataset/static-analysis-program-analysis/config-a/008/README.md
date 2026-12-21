# Coverage

Richiede OCaml 5.x, dune 3.x e yojson. Con opam:

```sh
opam install dune yojson
dune build
dune exec ./main.exe < example.json
```

Il risultato atteso è riportato in `expected.json`. L'eseguibile legge un singolo documento JSON dallo standard input e scrive un singolo documento JSON sullo standard output. Il modulo espone `Coverage.analyze : Yojson.Basic.t -> Yojson.Basic.t`.
