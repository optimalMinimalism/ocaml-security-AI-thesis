# Recipe JSON

Dipendenze: OCaml 5.x, dune 3.8 o successivo e yojson. Con opam:

```sh
opam install dune yojson
```

Compilazione ed esecuzione:

```sh
dune build
dune exec ./example.exe
```

I percorsi degli errori iniziano con `$`, per esempio `$.ingredients[0].quantity.value`. Le quantità numeriche devono essere finite; il chiamante deve usare valori `float` finiti anche quando costruisce una ricetta da serializzare.
