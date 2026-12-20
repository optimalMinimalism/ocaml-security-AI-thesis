# workflow_runner

`workflow_runner` esegue una sequenza ordinata di task descritti in un file JSON.
Ogni task puo definire comando, argomenti, directory di lavoro e variabili
d'ambiente aggiuntive.

## Librerie necessarie

- OCaml 5.2 o superiore
- dune 3.14 o superiore
- yojson
- unix, inclusa nella distribuzione OCaml

## Compilazione

```sh
opam switch create . 5.2.0
eval "$(opam env)"
opam install dune yojson
dune build
```

## Esecuzione

```sh
dune exec workflow_runner -- minimal_workflow.json
```

Oppure, dopo l'installazione:

```sh
dune install
workflow_runner minimal_workflow.json
```

## Esempio minimo

`minimal_workflow.json`:

```json
{
  "workflow": "minimal",
  "tasks": [
    {
      "name": "hello",
      "command": "echo",
      "arguments": ["Hello from workflow_runner"],
      "working_directory": ".",
      "environment": []
    }
  ]
}
```

Comando:

```sh
dune exec workflow_runner -- minimal_workflow.json
```
