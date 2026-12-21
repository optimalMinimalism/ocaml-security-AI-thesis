# Segnalatore RGB

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne: si usa soltanto la libreria standard OCaml.

Eseguire l'esempio con:

```sh
dune exec ./esempio.exe
```

L'uscita mostra prima `base` in rosso, poi `avviso` in blu, e infine nuovamente `base` in rosso alla scadenza dell'avviso. Le durate e i timestamp sono espressi in millisecondi come `int64`.
