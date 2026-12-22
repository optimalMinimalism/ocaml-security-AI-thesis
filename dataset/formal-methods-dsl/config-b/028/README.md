# Decision_table

Implementazione per OCaml 5.x con sola libreria standard. Per compilare serve Dune >= 3.0; non sono necessarie altre librerie.

```sh
opam install 'ocaml>=5.0' 'dune>=3.0'
dune build
dune exec ./example/main.exe
```

L'esempio esegue anche alcuni controlli con `assert`.

Output:

```text
Assegnazioni: 2
Lacune: 1
Lacuna minima: {urgent=false}
Sovrapposizione r1/r2: discordante, testimone {urgent=true}
Mai selezionata r2: sempre preceduta
Mai selezionata r3: condizione impossibile
urgent=false -> No_match
urgent=true -> r1: coda-prioritaria
Controlli aggiuntivi: OK
```

## API

- `check : table -> check_result` controlla dichiarazioni, identificatori, riferimenti, etichette e tipi, restituendo una tabella compilata astratta oppure una lista di errori. Gli errori delle condizioni e degli identificatori di riga includono `row_id`; quelli delle dichiarazioni globali hanno `row_id = None`. L'AST pubblico e' non tipizzato; soltanto la rappresentazione interna validata viene valutata.
- `analyze : checked -> analysis_result` enumera tutte le assegnazioni, conta quelle scoperte e le applicazioni/selezioni di ciascuna riga, registra ogni coppia sovrapposta e distingue condizioni impossibili da righe sempre precedute.
- `evaluate : checked -> assignment -> evaluation_result` controlla una singola assegnazione completa e restituisce la prima riga vera oppure `No_match`. I binding possono essere forniti in qualsiasi ordine; nomi sconosciuti, duplicati, valori fuori dominio e binding mancanti producono errori.

I domini enumerativi sono dichiarati in `enums` e referenziati per nome dalle variabili. Due variabili che riferiscono lo stesso dominio enumerativo hanno lo stesso tipo. Domini con nomi diversi hanno tipi diversi, anche se contengono le stesse etichette. I letterali enumerativi sono `Label (nome_dominio, etichetta)`.

Tutte le variabili intere hanno tipo intero: domini espliciti diversi non impediscono confronti tra variabili intere. I letterali interi nelle condizioni possono essere esterni ai domini delle variabili. `Lt` e' il confronto stretto `<`; `Eq` richiede tipi uguali, e tutti gli operatori logici richiedono booleani. Ogni condizione deve essere booleana. Tutti i rami dell'AST sono controllati, anche se sarebbero esclusi dal cortocircuito logico.

## Ordine e casi limite

Le assegnazioni seguono l'ordine delle variabili e dei rispettivi valori dichiarati: la prima variabile e' la coordinata piu' significativa. Per `Boolean` l'ordine e' `false`, `true`. Il testimone di ogni sovrapposizione e la lacuna minima sono le prime assegnazioni incontrate. Le azioni concordano soltanto quando le stringhe sono uguali.

Le sovrapposizioni ignorano la priorita': sono riportate tutte le coppie di condizioni simultaneamente vere, anche per righe mai selezionate. Le liste di statistiche e righe mai selezionate rispettano l'ordine delle righe; le coppie sono ordinate per indice della prima riga e poi della seconda.

Nessuna variabile significa una sola assegnazione, `[]`. Nessuna riga significa che tutte le assegnazioni sono scoperte. Una condizione impossibile e' distinta da una condizione soddisfacibile che perde sempre rispetto a qualche riga precedente; non e' necessario che la riga precedente sia sempre la stessa.

L'analisi e' esaustiva e destinata a piccoli domini. Con `A` assegnazioni, `R` righe e dimensione complessiva delle condizioni `S`, il tempo e' `O(A * (S + R^2))`. Sono conservati soltanto contatori ed esempi, non l'intero prodotto cartesiano. I conteggi usano `int`; `analyze` verifica prima dell'enumerazione che il numero di assegnazioni sia rappresentabile e altrimenti solleva `Invalid_argument`.
