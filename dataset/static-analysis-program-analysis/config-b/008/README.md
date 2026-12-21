# Coverage

Analizza la copertura di clausole senza eseguire azioni. L'ordine delle combinazioni segue il prodotto cartesiano degli ordini dei costruttori dichiarati, con l'ultima colonna che varia più rapidamente. Le classificazioni sono `irraggiungibile`, `parzialmente sovrapposta` e `priva di sovrapposizioni`.

## Dipendenze

OCaml 5.x, dune 3.x e yojson. Ad esempio, con opam:

```sh
opam install dune yojson
```

## Compilazione ed esecuzione

```sh
dune build
 dune exec ./main.exe < example.json
```

Il risultato atteso, formattato per leggibilità, è in `example-output.json`. La seconda clausola si sovrappone alla prima sulla combinazione `["Red", "Small"]`; `["Blue", "Large"]` rimane scoperta.

Per utilizzare il modulo da un altro eseguibile dune, aggiungere `coverage` alle sue librerie e chiamare `Coverage.analyze` con un valore `Yojson.Basic.t`.
