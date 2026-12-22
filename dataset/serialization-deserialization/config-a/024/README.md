# Formula_json

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Il modulo usa Yojson.Basic e la libreria standard.

Installazione delle dipendenze in uno switch OCaml 5.x:

```sh
opam install 'dune>=3.0' yojson
```

Compilazione ed esecuzione dell'esempio:

```sh
dune build
dune exec ./main.exe
```

L'esempio legge una chiamata SUM contenente un'operazione binaria, la serializza e verifica una seconda conversione a partire da un albero OCaml.

API:

```ocaml
Formula_json.decode : string -> (Formula_json.expr, Formula_json.error) result
Formula_json.encode : Formula_json.expr -> (string, Formula_json.error) result
```

Gli errori indicano il valore interessato, per esempio `$.args[0].left.address`. Gli errori sintattici usano `$`. I campi aggiuntivi vengono ignorati. I numeri sono convertiti in float, con il normale arrotondamento IEEE 754; i risultati non finiti sono rifiutati. Anche gli interi JSON oltre la capacità del tipo int OCaml vengono accettati se la loro conversione produce un float finito. Non vengono calcolate formule né verificate l'esistenza delle celle o la disponibilità delle funzioni.
