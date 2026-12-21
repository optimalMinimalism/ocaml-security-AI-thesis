# Distributor

Richiede OCaml 5.x, Dune 3.x e la libreria Unix distribuita con OCaml. Non sono necessarie altre librerie.

Esempio minimo, eseguito in una directory vuota:

```sh
mkdir input
printf 'A\n' > input/a.txt
printf 'B\n' > input/b.txt
printf 'C\n' > input/c.txt
dune exec ./main.exe -- input station1 station2 0
```

Con destinazioni inizialmente inesistenti, l'output è:

```text
Preview:
input/a.txt -> station1/a.txt
input/b.txt -> station2/b.txt
input/c.txt -> station1/c.txt
Execution:
input/a.txt -> station1/a.txt [moved]
input/b.txt -> station2/b.txt [moved]
input/c.txt -> station1/c.txt [moved]
Next index: 1
```

La verifica dell'esistenza della destinazione e `Unix.rename` sono operazioni separate: per evitare sovrascritture concorrenti, nessun altro processo deve creare o sostituire i percorsi di destinazione durante l'esecuzione. Le cartelle di destinazione devono trovarsi sullo stesso filesystem dell'ingresso.
