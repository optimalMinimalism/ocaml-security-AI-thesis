# Vincoli temporali

Dipendenze: OCaml 5.x, Dune 3.x e Zarith. Per esempio, con opam:

```sh
opam install dune zarith
```

Eseguire l'esempio dalla radice del progetto:

```sh
dune exec ./example.exe
```

L'esempio fissa `origine` a 0 e `inizio` a 2; la durata tra `inizio` e `fine` è compresa fra 3 e 5. Pertanto gli intervalli sono rispettivamente `[0, 0]`, `[2, 2]` e `[5, 7]`. L'assegnazione concreta visualizzata può scegliere qualunque soluzione valida.

La variante aggiunge una durata massima di 1, incompatibile con la durata minima di 3. Il ciclo stampato contiene gli archi consecutivi `inizio --(durata_impossibile, 1)--> fine` e `fine --(durata_minima, -3)--> inizio`, eventualmente con un punto di partenza diverso; la somma è -2.

Gli intervalli sono margini individuali: non tutte le combinazioni dei loro estremi sono necessariamente realizzabili insieme.
