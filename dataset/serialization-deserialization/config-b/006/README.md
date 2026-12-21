# Recipe_json

Richiede OCaml 5.x, dune 3.x e yojson. Con opam:

```sh
opam install dune yojson
dune build
dune exec ./example.exe
```

L'esempio serializza una ricetta e la rilegge dalla stringa JSON. `of_json` riceve un valore `Yojson.Safe.t`: per un file si può usare `Yojson.Safe.from_file`, gestendo separatamente eventuali errori di I/O e di sintassi JSON. `to_json` omette `note` se è `None`, ma conserva una stringa vuota come `Some ""`. Le quantità numeriche devono essere finite; la conversione di interi JSON molto grandi in `float` può comportare arrotondamento.
