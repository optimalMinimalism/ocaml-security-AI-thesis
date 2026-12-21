# Esploratore di dominatori e cicli naturali

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Le sole dipendenze aggiuntive sono dune e yojson; il codice usa Yojson.Basic e la libreria standard.

Con un ambiente opam OCaml 5.x attivo:

```sh
opam install 'dune>=3.0' yojson
dune build
dune exec ./main.exe -- example.json
```

Il risultato dell'esempio è in `expected.json`. Il grafo contiene un ciclo di intestazione `a`, con latch `b`, e non ha blocchi di uscita.

Uso come libreria:

```ocaml
let result = Loops.analyze (Yojson.Basic.from_file "example.json")
```

`dominators` è un oggetto che associa ogni identificatore raggiungibile alla lista dei suoi dominatori. `immediate_dominators` associa ciascun blocco raggiungibile al dominatore immediato, con `null` per l'ingresso. `back_edges` contiene oggetti con `source` e `target`. `loops` contiene intestazione, latch e membri dei cicli uniti per intestazione. `containment` contiene tutte le inclusioni proprie, comprese quelle transitive; cicli con insiemi uguali non producono una relazione di contenimento.

Gli identificatori sono stringhe, confrontate con `String.compare`. Le liste di identificatori e le chiavi degli oggetti indicizzati per blocco sono ordinate lessicograficamente. Gli archi sono ordinati per `(source, target)`, i cicli per `header` e le relazioni per `(inner, outer)`. L'ordine dei campi degli oggetti descrittivi è fisso. Successori duplicati sono trattati come un solo arco.

Il calcolo usa esclusivamente il sottografo raggiungibile: prima visita il grafo, poi calcola i dominatori mediante intersezioni fino al punto fisso. Un arco è di ritorno quando il suo arrivo domina la partenza. Ogni ciclo naturale viene costruito risalendo i predecessori senza attraversare l'intestazione; gli autoarchi producono inizialmente il solo nodo intestazione. Infine i cicli con intestazione comune vengono uniti e confrontati per inclusione propria. Le visite usano pile esplicite e terminano anche in assenza di uscite.

Input malformati generano `Invalid_argument` nella libreria; l'eseguibile segnala errori di input o lettura su stderr e termina con codice 1. Senza percorso termina con codice 2.
