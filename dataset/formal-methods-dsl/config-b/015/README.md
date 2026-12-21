# Analizzatore a intervalli

Richiede OCaml 5.x, Dune >= 3.8, Menhir, Zarith e Yojson. Per esempio con opam:

```sh
opam install dune menhir zarith yojson
dune build
dune exec ./main.exe -- example.dsl 0 2
```

L'API è `Analyzer.analyze ~widening_delay ~narrowing_steps source`. Le coordinate degli errori sono indicizzate da 1. Gli estremi finiti sono numeri JSON quando rappresentabili da un `int` OCaml, altrimenti stringhe decimali; gli infiniti sono stringhe. Gli stati irraggiungibili sono rappresentati con `reachable: false`. Le classificazioni sono `proven`, `contradicted`, `indeterminate` e `unreachable`.

Rapporto atteso per l'esempio:

```json
{
  "loops": {
    "L": {
      "invariant": { "reachable": true, "variables": { "x": [0, 3] } },
      "ascent_iterations": 2,
      "narrowing_iterations": 2
    }
  },
  "assertions": {
    "A": {
      "environment": { "reachable": true, "variables": { "x": [3, 3] } },
      "classification": "proven"
    }
  }
}
```

Le iterazioni contano le applicazioni del funzionale, inclusa quella che rileva la stabilizzazione. I conteggi dei cicli interni comprendono tutte le rianalisi durante il calcolo, ma non la visita finale del rapporto.
