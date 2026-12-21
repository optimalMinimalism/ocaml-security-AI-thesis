# Proof checker

Dipendenze: OCaml 5.x, Dune 3.8 o successivo e Yojson (per esempio `opam install dune yojson`).

Compilazione ed esecuzione:

```sh
dune build
dune exec ./main.exe < example.json
```

Il risultato dell'esempio è:

```json
{"conclusion":"(A -> A)","used_globals":[]}
```

Gli identificatori atomici iniziano con una lettera ASCII o `_` e possono contenere anche cifre e apostrofi. `false` è riservato. Gli identificatori delle ipotesi sono stringhe JSON. Il programma legge un documento JSON dallo standard input; gli errori sono scritti sullo standard error e producono un codice di uscita diverso da zero. La libreria espone `Proof_checker.check`.
