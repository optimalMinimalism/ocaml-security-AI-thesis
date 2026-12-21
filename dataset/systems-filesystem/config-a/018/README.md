# Rename plan

Dipendenze: OCaml 5.x, Dune 3.x e la libreria Unix distribuita con OCaml.

Esempio minimo (in una nuova directory di prova):

```sh
mkdir prova
printf 'primo\n' > prova/a.txt
printf 'secondo\n' > prova/b.txt
dune exec ./example.exe -- --preview prova
dune exec ./example.exe -- --execute prova
```

L'anteprima mostra i passaggi senza modificare i file. L'esecuzione scambia i nomi e riporta i passaggi completati e la posizione finale di ogni documento. Il piano presuppone che nessun altro processo modifichi la directory tra preparazione ed esecuzione. Ogni piano può essere eseguito una sola volta.
