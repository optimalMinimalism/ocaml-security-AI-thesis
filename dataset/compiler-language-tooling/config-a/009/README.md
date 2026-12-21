# Rename

Dipendenze: OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne.

Eseguire l'esempio con:

```sh
dune exec ./demo.exe
```

Output previsto:

```text
Modificati: [1, 2]
Scope_conflict: [13]
```

La funzione restituisce gli identificativi in ordine crescente. Se la selezione e il nome sono entrambi errati, viene segnalata prima la selezione assente.
