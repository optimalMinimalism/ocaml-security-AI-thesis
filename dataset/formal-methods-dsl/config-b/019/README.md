# Resolver

Richiede OCaml 5.x e Dune 3.x. Dipendenze OCaml: esclusivamente la libreria standard.

Eseguire l'esempio dalla radice del progetto:

```sh
dune exec ./example.exe
```

Output previsto:

```text
A.x=0, Let x=3, riferimento locale=3
nodo 27: x ambiguo tra A, C
```

Nel primo caso il corpo del `Let` usa il simbolo locale, mentre l'inizializzatore usa l'esportazione qualificata di A. Nel secondo caso A e C esportano entrambi `x` e sono aperti: il riferimento semplice è ambiguo. Il rapporto conserva grafo e componenti anche in presenza di errori; gli archi verso moduli inesistenti sono nel grafo ma non introducono vertici nelle componenti.
