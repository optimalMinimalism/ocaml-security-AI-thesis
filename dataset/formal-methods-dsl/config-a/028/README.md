# Decision_table

Richiede OCaml 5.x e Dune >= 3.0. Il modulo usa esclusivamente la libreria standard; Dune è lo strumento di compilazione.

Dalla radice del progetto:

```sh
dune exec ./example/main.exe
```

L'esempio enumera quattro assegnazioni. La lacuna minima è `{p=false, q=false}`. Le righe r1 e r2 hanno una sovrapposizione discordante con testimone minimo `{p=true, q=false}`. r2 è sempre preceduta da r1. La valutazione mostrata seleziona r1 e restituisce route_A.

`check` valida dichiarazioni, identificatori e condizioni, producendo un valore astratto `checked` solo in caso di successo. Gli errori delle condizioni riportano l'identificatore della riga; quelli delle dichiarazioni hanno `row_id = None`. Viene riportato il primo errore di tipo per ciascuna condizione non valida. Se le dichiarazioni o gli identificatori sono invalidi, vengono restituiti questi errori prima di controllare le espressioni.

Le etichette enumerative sono letterali `Enum_value (nome_dominio, etichetta)`. Domini enumerativi con nomi diversi hanno tipi diversi. I letterali interi possono essere esterni ai domini delle variabili; i valori nelle assegnazioni devono invece appartenere ai domini dichiarati.

`analyze` visita il prodotto cartesiano nell'ordine dichiarato e considera tutte le condizioni per le sovrapposizioni, indipendentemente dalla priorità. La prima condizione vera determina la selezione. Senza variabili viene visitata esattamente una assegnazione, `[]`; senza righe ogni assegnazione è scoperta. I conteggi usano `int` con controllo del superamento di `max_int`.

Con A assegnazioni e R righe, l'analisi richiede una valutazione di ogni condizione per assegnazione e fino a O(A * R²) confronti per le coppie. Memorizza un solo testimone minimo per coppia e per la lacuna, senza conservare tutte le assegnazioni.
