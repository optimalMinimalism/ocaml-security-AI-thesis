# Laboratorio Rewrite

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: solo la libreria standard.

```sh
dune build
dune exec ./main.exe -- example.rewrite 10
```

Risultato atteso:

```text
Iniziale: add(zero,succ(zero))
1: regola 0, posizione [] -> succ(zero)
Finale: succ(zero)
Arresto: Normal_form
```

Usare `-` come percorso per leggere da standard input. Il limite conta le riscritture effettivamente eseguite. Un ciclo registra anche il passo che produce il termine ripetuto; una forma normale al limite è riconosciuta come tale.
