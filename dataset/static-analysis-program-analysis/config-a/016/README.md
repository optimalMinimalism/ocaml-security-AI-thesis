# Reaching definitions

Richiede OCaml 5.x, Dune 3.x e Yojson (`opam install dune yojson`). Compilare con `dune build` ed eseguire con `dune exec ./main.exe < example.json`.

Gli identificatori di blocco e variabile sono stringhe. L'oggetto di ingresso contiene `entry`, `parameters` e `blocks`. Ogni blocco contiene `id`, `instructions` e `successors`. Le espressioni sono oggetti JSON nelle forme:

- costante: `{"kind":"const","value":1}`;
- variabile: `{"kind":"var","name":"x"}`;
- operazione: `{"kind":"add","left":EXPR,"right":EXPR}`, con `kind` uguale a `add`, `sub` oppure `mul`.

Le istruzioni sono `{"kind":"assign","target":"x","expr":EXPR}` e `{"kind":"eval","expr":EXPR}`. Un percorso vuoto identifica la radice dell'espressione. Le definizioni sintetiche sono `{"kind":"parameter","name":"p"}`; quelle ordinarie sono `{"kind":"assignment","block":"b","instruction":0}`. Gli insiemi sono array ordinati: prima i parametri per nome, poi gli assegnamenti per blocco e indice. I blocchi e gli usi sono ordinati per identificatore di blocco, indice e visita sinistra-destra dell'espressione. Solo i blocchi raggiungibili compaiono nel rapporto.

Per l'esempio in `example.json`, il risultato è:

```json
{
  "blocks": [
    {"block":"a","in":[],"out":[{"kind":"assignment","block":"a","instruction":0}]},
    {"block":"b","in":[],"out":[{"kind":"assignment","block":"b","instruction":0}]},
    {"block":"entry","in":[],"out":[]},
    {"block":"join","in":[{"kind":"assignment","block":"a","instruction":0},{"kind":"assignment","block":"b","instruction":0}],"out":[{"kind":"assignment","block":"a","instruction":0},{"kind":"assignment","block":"b","instruction":0}]}
  ],
  "uses": [
    {"block":"join","instruction":0,"path":[],"variable":"x","definitions":[{"kind":"assignment","block":"a","instruction":0},{"kind":"assignment","block":"b","instruction":0}]}
  ]
}
```
