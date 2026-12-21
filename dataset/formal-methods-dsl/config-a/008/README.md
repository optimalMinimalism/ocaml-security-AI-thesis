Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne.

Eseguire:

```sh
dune exec ./main.exe
```

L'esempio esplora la rete con `pending=1` e `done=0` e cerca `pending=0, done=1`. Output:

```text
Cammino: finish
```
