# Laboratorio di interpretazione astratta

Richiede OCaml 5.x, Dune >= 3.11, Zarith, Yojson e Menhir. Il lexer viene generato da ocamllex, incluso nella distribuzione OCaml.

Installazione e compilazione:

```sh
opam switch create . 5.2.1
opam install . --deps-only
opam exec -- dune build
```

Esempio minimo:

```sh
opam exec -- dune exec ./main.exe -- example.dsl 0 2
```

Il rapporto atteso è riportato integralmente in `expected.json`. La salita applica due volte il funzionale: passa da [0,0] a [0,+inf] e verifica la stabilità. Il narrowing passa a [0,3] e verifica la stabilità con la seconda applicazione. L'uscita è [3,3] e l'asserzione A è dimostrata.

Uso come libreria nello stesso workspace Dune: aggiungere `interval_lab` e `yojson` alle libraries del proprio eseguibile.

```ocaml
let source = "var x in [0, 0]; while L (x < 3) { x := x + 1; } assert A (x == 3);"
let () =
  match Analyzer.analyze ~widening_delay:0 ~narrowing_steps:2 source with
  | Ok report -> print_endline (Yojson.Basic.pretty_to_string report)
  | Error message -> prerr_endline message
```

Le colonne e le righe degli errori partono da 1; le colonne contano byte. Gli identificatori sono ASCII e le parole chiave sono riservate. Le costanti possono avere segno; gli operatori binari + e - hanno la stessa precedenza e sono associativi a sinistra. Le dichiarazioni devono precedere tutte le istruzioni. Gli intervalli iniziali vuoti o con infinito come unico valore sono rifiutati.

Gli ambienti irraggiungibili sono rappresentati da {"reachable":false}; gli altri includono una mappa `variables`. Gli estremi finiti sono numeri JSON quando rappresentabili da un int OCaml, altrimenti stringhe decimali: Yojson.Basic non offre interi arbitrariamente grandi. Gli infiniti sono sempre le stringhe "-inf" e "+inf". Tutti i calcoli sui valori del DSL usano Zarith.

Le mappe delle variabili e delle etichette sono ordinate con String.compare. `ascending_iterations` e `narrowing_iterations` contano le applicazioni del funzionale, inclusa quella che rileva la stabilità. Si eseguono al massimo narrowing_steps applicazioni di narrowing. Le rianalisi dei cicli annidati durante entrambe le fasi contribuiscono ai rispettivi contatori per etichetta. Anche un ciclo irraggiungibile viene analizzato sullo stato Bottom e riceve i relativi conteggi.

Le asserzioni non restringono lo stato. Il rapporto viene costruito in una visita finale separata che ricalcola senza conteggi gli invarianti necessari sotto gli ingressi stabilizzati, visita una sola volta ogni punto sintattico e non conserva classificazioni provvisorie. Un corpo di ciclo è visitato con il filtro vero dell'invariante finale; l'uscita usa il filtro falso.
