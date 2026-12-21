# Analizzatore a intervalli

Richiede OCaml 5.x, Dune >= 3.8, Menhir, Zarith e Yojson. Per esempio, con opam:

```sh
opam install dune menhir zarith yojson
dune build
dune exec ./main.exe -- 0 2 example.dsl
```

L'API è `Analyzer.analyze ~widening_delay ~narrowing_steps source`; i parametri negativi producono un errore. Gli estremi finiti sono stringhe decimali per preservare interi di precisione arbitraria; gli infiniti sono `-inf` e `+inf`. Gli stati irraggiungibili hanno `reachable: false`. Le classificazioni sono `proved`, `contradicted`, `unknown` e `unreachable`. I conteggi comprendono tutte le applicazioni del funzionale durante l'analisi, incluse le rianalisi dei cicli annidati; la visita finale non è conteggiata.

Rapporto atteso per l'esempio:

```json
{
  "loops": {
    "L": {
      "invariant": { "reachable": true, "variables": { "x": ["0", "3"] } },
      "ascent_iterations": 2,
      "narrowing_iterations": 2
    }
  },
  "assertions": {
    "A": {
      "environment": { "reachable": true, "variables": { "x": ["3", "3"] } },
      "classification": "proved"
    }
  }
}
```
