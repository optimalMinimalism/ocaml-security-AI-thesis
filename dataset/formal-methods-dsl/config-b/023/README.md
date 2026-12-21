# Equivalenza di DFA

Richiede OCaml 5.x, Dune >= 3.0 e Yojson >= 2.0. Non usa librerie di automi.

```sh
opam install . --deps-only
dune build
dune runtest
dune exec bin/main.exe -- examples/left.json examples/right.json
```

Risultato dell'esempio (differenza sulla parola vuota):

```json
{
  "equivalent": false,
  "word": [],
  "left_path": ["q"],
  "right_path": ["r"],
  "left_accepts": true,
  "right_accepts": false
}
```

La CLI scrive il risultato JSON su stdout e termina con codice 0 sia per equivalenza sia per differenza. Per errori di caricamento scrive un oggetto `{"error":"..."}` su stderr e termina con codice 2. Le diagnostiche riportano il file e il campo; `$` indica la radice o un errore sintattico del documento.

API principale:

```ocaml
let result = Equivalence.compare_json left_json right_json
```

L'API restituisce `Ok risultato` oppure `Error messaggio`; identifica gli input come `left` e `right`. La variante `compare_json_named` permette di indicare i nomi dei file.

I nomi degli stati devono essere distinti; alfabeti e insiemi accettanti sono interpretati come insiemi (ripetizioni consentite). Sono rifiutati riferimenti non dichiarati, transizioni duplicate e campi JSON duplicati. I campi aggiuntivi sono ignorati.

La ricerca in ampiezza esplora il prodotto dei DFA sull'unione degli alfabeti, con simboli ordinati tramite `String.compare`. Ogni coppia viene visitata una sola volta: il primo testimone ha lunghezza minima e, a parità di lunghezza, ordine lessicografico minimo. I simboli sono stringhe atomiche, non singoli caratteri. Il pozzo implicito è rappresentato internamente separatamente dai nomi e nei percorsi JSON con `null`; ogni percorso contiene anche lo stato iniziale. Il prodotto ha al massimo `(n_left + 1) * (n_right + 1)` coppie; ogni coppia esplorata considera tutti i simboli dell'alfabeto unito.
