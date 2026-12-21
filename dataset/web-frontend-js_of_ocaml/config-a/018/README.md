# Cruscotto consumi

Dipendenze: OCaml 5.x, dune 3.8 o successivo, js_of_ocaml, js_of_ocaml-lwt e lwt. Con opam:

```sh
opam switch create energy-dashboard 5.2.1
opam install dune js_of_ocaml js_of_ocaml-compiler lwt
```

Dalla cartella del progetto:

```sh
dune build main.bc.js
```

Aprire `index.html` nel browser e scegliere `letture.csv` tramite il selettore del file. In alternativa, servire la cartella con `python3 -m http.server 8000` e aprire `http://localhost:8000/`. Selezionare una barra con il mouse oppure con Tab e Invio o Spazio. Le tariffe iniziali sono esempi modificabili; una tariffa vuota o non valida è considerata zero e viene segnalata.
