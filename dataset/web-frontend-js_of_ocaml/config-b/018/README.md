# Cruscotto consumi

## Dipendenze

OCaml 5.x, dune 3.8 o successiva, js_of_ocaml, js_of_ocaml-lwt e lwt. Con opam, dopo aver creato e attivato uno switch OCaml 5:

```sh
opam install dune js_of_ocaml js_of_ocaml-compiler lwt
```

## Compilazione e avvio

```sh
dune build main.bc.js
python3 -m http.server 8000
```

Aprire `http://localhost:8000/` e scegliere `letture.csv` tramite il selettore del file. Il file rimane nel browser. Filtri e tariffe si aggiornano immediatamente; selezionare una barra con il mouse oppure con Tab e Invio o Spazio. Le tariffe vuote o non valide vengono considerate zero. Un caricamento valido sostituisce le letture precedenti; se il file non è valido, queste restano disponibili e viene mostrato un errore.
