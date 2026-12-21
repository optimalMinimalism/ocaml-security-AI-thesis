# Coverage

Richiede OCaml 5.x, dune >= 3.0 e yojson. Il modulo usa soltanto la libreria standard e Yojson.Basic.

## Compilazione ed esecuzione

In un ambiente opam con OCaml 5.x:

```sh
opam install dune yojson
dune build
dune exec ./main.exe < example.json
```

Il risultato atteso e in `expected.json`; spaziatura e ritorni a capo del JSON possono differire. L'eseguibile legge un documento da standard input e scrive il risultato JSON su standard output. Gli errori vengono scritti su standard error, con codice di uscita 1.

## API

```ocaml
let document = Yojson.Basic.from_file "example.json" in
let result = Coverage.analyze document in
Yojson.Basic.pretty_to_channel stdout result
```

`Coverage.analyze : Yojson.Basic.t -> Yojson.Basic.t` non esegue azioni: confronta esclusivamente i pattern con le combinazioni del prodotto.

Le colonne seguono l'ordine di `columns`; ogni dominio segue l'ordine dei costruttori nella dichiarazione corrispondente. Nel prodotto cartesiano l'ultima colonna varia piu velocemente. Anche `missing` e ogni lista `newly_covered` rispettano questo ordine. Le clausole mantengono l'ordine di input; gli `id` sono conservati come valori JSON.

Nell'esempio, la prima clausola copre Red/On e Red/Off. La seconda corrisponde a Red/On e Blue/On, ma aggiunge soltanto Blue/On: e quindi parzialmente sovrapposta. Blue/Off rimane scoperta.

Le classificazioni sono `irraggiungibile` quando `new_count = 0`, `parzialmente sovrapposta` quando `0 < new_count < matched_count`, e `priva di sovrapposizioni` negli altri casi. Con `clauses: []` tutte le combinazioni sono mancanti.

Il prodotto viene materializzato una volta, con limite di 10000 combinazioni. Per N combinazioni, K clausole e D colonne, il confronto richiede O(K * N * D) tempo; lo spazio comprende il prodotto e il risultato restituito.
