# Library_archive

Richiede OCaml 5.x, dune >= 3.11 e yojson >= 2.0.

```sh
opam install . --deps-only
dune build
dune exec ./demo.exe
```

Il programma aggiunge un lettore e un prestito nella stessa transazione,
conferma la revisione 2, annulla una restituzione nella transazione successiva
e verifica il ricaricamento dell'archivio compatto.

`record_of_json` verifica il formato del singolo record; `load` controlla
sequenza, revisioni e integrità dei riferimenti. Una transazione usa uno
stato provvisorio immutabile, pubblicato solo al commit. Gli errori lasciano
visibili soltanto lo snapshot valido e le transazioni già confermate.
Gli avvisi segnalano una transazione scartata a fine input; un abort esplicito
è un'operazione regolare. Gli ID dei prestiti restituiti possono essere
riutilizzati, perché lo stato conserva soltanto i prestiti attivi.

Lo stato è un record privato: si possono leggere le liste, mentre gli stati
coerenti vengono costruiti dal caricatore. Le ricerche usano liste della
libreria standard; la validazione di snapshot grandi può richiedere tempo
quadratico. Le revisioni sono limitate all'intervallo non negativo di `int`.
