# Distributor

Dipendenze: OCaml 5.x, Dune 3.x e la libreria `unix` distribuita con OCaml. Non sono necessarie altre librerie.

Esempio da una cartella di lavoro pulita:

```sh
dune build
mkdir -p example/in
printf 'A\n' > example/in/a.txt
printf 'B\n' > example/in/b.txt
printf 'C\n' > example/in/c.txt
dune exec ./main.exe -- preview example/in 0 example/postazione1 example/postazione2
dune exec ./main.exe -- execute example/in 0 example/postazione1 example/postazione2
```

Anteprima:

```text
preview [0] example/in/a.txt -> example/postazione1/a.txt
preview [1] example/in/b.txt -> example/postazione2/b.txt
preview [0] example/in/c.txt -> example/postazione1/c.txt
```

Esecuzione, se non si verificano errori:

```text
moved [0] example/in/a.txt -> example/postazione1/a.txt
moved [1] example/in/b.txt -> example/postazione2/b.txt
moved [0] example/in/c.txt -> example/postazione1/c.txt
next_index: 1
```

Per la distribuzione successiva usare `1` come indice iniziale. I conflitti e gli errori non consumano il turno. La lettura della cartella di ingresso e la validazione sono operazioni preliminari: i loro errori interrompono la chiamata. Le destinazioni possono ripetersi nella lista, purché non coincidano con l'ingresso.

La verifica del conflitto con `lstat` seguita da `Unix.rename` non è atomica: è necessario garantire che nessun altro processo crei o sostituisca i percorsi di destinazione durante l'esecuzione. Anche i file di ingresso devono rimanere stabili durante l'elencazione e gli spostamenti.
