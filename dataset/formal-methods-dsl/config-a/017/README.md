# Vincoli temporali

Dipendenze: OCaml 5.x, Dune 3.x e Zarith (pacchetti opam `ocaml`, `dune` e `zarith`). Esecuzione dalla radice del progetto:

```sh
dune exec ./example.exe
```

Il primo piano fissa `inizio` a 2 e consente `fine` tra 5 e 7. La variante aggiunge una scadenza a 4 ed è incompatibile. Il programma stampa un ciclo orientato con identificatori, pesi e somma negativa; l'ordine iniziale degli archi può variare. Gli intervalli indicano le possibilità individuali, non la realizzabilità simultanea di ogni combinazione di estremi.
