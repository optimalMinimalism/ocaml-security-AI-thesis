# Inventory

Dipendenze: OCaml 5.x, Dune 3.x, Unix (distribuito con OCaml) e Yojson (`opam install dune yojson`).

Esempio minimo:

```sh
mkdir -p documenti
printf 'prima\n' > documenti/esempio.txt
dune exec ./main.exe -- documenti prima.json dopo.json
```

Quando il programma si ferma, in un altro terminale eseguire ad esempio:

```sh
printf 'dopo la modifica\n' >> documenti/esempio.txt
```

Premere Invio nel primo terminale per acquisire il secondo inventario e stampare il confronto. Conservare i JSON fuori dalla directory inventariata per evitare che vengano inclusi. Le dimensioni sono memorizzate nel JSON come stringhe decimali per preservare esattamente i valori int64. Gli errori di accesso al filesystem sono propagati; la scansione non è una fotografia atomica se la directory cambia contemporaneamente.
