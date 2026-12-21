# Equivalenza di automi deterministici

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Non usa librerie di automi.

## Installazione ed esecuzione

In un ambiente opam con OCaml 5.x:

```sh
opam install 'dune>=3.0' yojson
dune build
dune exec bin/main.exe -- examples/left.json examples/right.json
```

Il comando produce:

```json
{
  "equivalent": false,
  "word": [],
  "left_path": ["L"],
  "right_path": ["R"],
  "left_accepts": true,
  "right_accepts": false
}
```

I due automi differiscono già sulla parola vuota. Ogni percorso contiene lo stato iniziale e uno stato aggiuntivo per ciascun simbolo consumato. Il pozzo implicito è rappresentato da `null`, assorbe tutti i simboli e non è accettante. Un nome di stato come `"null"` rimane una stringa distinta dal pozzo.

Se i linguaggi coincidono, l'output è `{"equivalent":true}`. Una comparazione completata termina con codice 0 anche se i linguaggi differiscono. Gli errori terminano con codice 2 e vengono scritti su stderr, indicando il file e il campo; `$` indica l'intero documento o un errore di lettura/sintassi JSON.

## Uso della libreria

Collegare `dfa_equivalence` e `yojson` nel proprio file dune. Il modulo pubblico è `Equivalence`:

```ocaml
let result =
  Equivalence.compare_json
    (Yojson.Basic.from_file "examples/left.json")
    (Yojson.Basic.from_file "examples/right.json")
```

`compare_json` restituisce `(Yojson.Basic.t, string) result`; gli errori di validazione identificano gli input come `left` e `right`. La variante `compare_json_named` permette di indicare i nomi dei file. Il caricamento sintattico dei file è responsabilità del chiamante; la CLI lo gestisce esplicitamente.

Gli stati devono essere distinti. Tutti i riferimenti vengono verificati, e ogni coppia stato-simbolo può comparire una sola volta nelle transizioni, anche quando le destinazioni coincidono. Le ripetizioni negli array `alphabet` e `accepting` sono interpretate come ripetizioni di elementi di un insieme. I campi aggiuntivi sono ignorati; i campi obbligatori duplicati sono rifiutati.

La ricerca visita in ampiezza il prodotto degli automi completati sull'unione degli alfabeti. Espande i simboli in ordine `String.compare`: il primo disaccordo fornisce una parola di lunghezza minima e, a parità di lunghezza, lessicograficamente minima. I simboli sono stringhe atomiche, non singoli caratteri. Il prodotto viene esplorato solo per la parte raggiungibile; la tabella dei predecessori permette di ricostruire la parola senza conservare una copia di ogni prefisso.
