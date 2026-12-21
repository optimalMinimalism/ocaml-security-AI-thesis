# Rewrite

Richiede OCaml 5.x e Dune 3.x; non usa librerie oltre alla libreria standard di OCaml.

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./main.exe -- 10 < example.rewrite
```

Output:

```text
Initial: add(zero,succ(zero))
Step 1: rule 0 at [] -> succ(zero)
Final: succ(zero)
Reason: Normal_form
```

L'argomento è il numero massimo non negativo di passi. Le posizioni e gli indici delle regole sono a base zero; `Cycle i` indica l'indice della precedente occorrenza, contando il termine iniziale come indice zero. Gli errori nel testo riportano offset in byte a partire da zero.
