# Equivalenza di DFA

Dipendenze: OCaml 5.x, Dune 3.8 o successivo e Yojson. Ad esempio, con opam:

```sh
opam install dune yojson
dune build
dune exec ./bin/main.exe -- examples/left.json examples/right.json
```

L'output dell'esempio è:

```json
{"equivalent":false,"word":[],"left_path":["q"],"right_path":["r"],"left_accepts":true,"right_accepts":false}
```

La libreria espone `Equivalence.compare_json`. Gli errori restituiti dall'API sono prefissati da `left` o `right` e indicano il campo; la CLI sostituisce il prefisso con il percorso del file, scrive l'errore su stderr ed esce con codice 1. Uso errato della CLI: codice 2. Il risultato corretto è scritto su stdout con codice 0.

Gli alfabeti non possono contenere duplicati. I duplicati in `accepting` sono accettati e non cambiano il linguaggio. Lo stato pozzo implicito è rappresentato da `null` nei percorsi.
