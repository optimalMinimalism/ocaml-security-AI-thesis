# Proof checker

Dipendenze: OCaml 5.x, Dune 3.x e Yojson. Per esempio, con opam:

```sh
opam install dune yojson
dune build
dune exec ./main.exe < example.json
```

L'esempio restituisce:

```json
{"conclusion":"A -> A","used_globals":[]}
```

L'eseguibile legge un documento JSON dallo standard input e scrive un risultato JSON sullo standard output. In caso di errore scrive un oggetto con campo `error` ed esce con stato 1. La libreria espone `Proof_checker.check`, che restituisce `Ok` con il risultato oppure `Error` con percorso e motivo.

Gli identificatori atomici iniziano con una lettera ASCII o `_` e proseguono con lettere ASCII, cifre, `_` o apostrofi. La parola `false` è riservata. Gli identificatori delle ipotesi sono stringhe JSON arbitrarie. Le formule in uscita usano parentesi sufficienti a preservarne la struttura.
