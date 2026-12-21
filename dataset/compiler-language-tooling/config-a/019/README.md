# Analisi delle variabili vive

Dipendenze: OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne.

Eseguire dalla directory del progetto:

```sh
dune exec ./main.exe
```

L'esempio contiene il ciclo `loop`, una biforcazione verso `loop` o `exit` e l'assegnazione non viva `entry[1]`. Gli indici delle istruzioni partono da zero. Le liste di predecessori seguono l'ordine dei blocchi in input; i successori seguono l'ordine del terminatore. Le variabili sono stampate in ordine lessicografico.
