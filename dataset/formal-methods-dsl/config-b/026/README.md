# Datalog positivo in OCaml

## Dipendenze ed esecuzione

- OCaml 5.x.
- Dune >= 3.0 come strumento di compilazione.
- Soltanto la libreria standard OCaml; nessuna libreria esterna.

Dalla radice del progetto:

```sh
dune build
dune exec ./example/main.exe
```

L'esempio stampa i due archi iniziali, `reach(a, b)`, `reach(b, c)` e `reach(a, c)`. Le risposte sono `{Node = b}` e `{Node = c}`. La spiegazione di `reach(a, c)` usa la regola 1 al round 2, con premesse `reach(a, b)` ed `edge(b, c)`; `reach(a, b)` usa la regola 0 al round 1.

## API e convenzioni

`materialize ~query:goal ~facts ~rules ()` valida insieme fatti, regole e interrogazione. Restituisce tutti gli errori oppure un database immutabile. Il parametro opzionale `query` serve solo alla validazione; le risposte si ottengono con `query db goal`. Ometterlo permette di materializzare una base indipendentemente da una specifica interrogazione.

Gli indici di fatti, regole e atomi del corpo partono da zero. L'arità di riferimento è quella della prima occorrenza, visitando fatti, regole (testa e poi corpo), quindi interrogazione. Ogni occorrenza discordante è segnalata. Gli errori sulle variabili sono distinti per nome e ordinati lessicograficamente nella rispettiva origine. Sono segnalati anche fatti non ground e corpi vuoti.

`facts db` restituisce un insieme ordinato come lista. I fatti si confrontano prima per nome del predicato, poi per lista degli argomenti, usando l'ordine lessicografico delle stringhe OCaml.

`query db goal` restituisce sostituzioni distinte: nomi delle variabili ordinati e risposte ordinate lessicograficamente per lista di associazioni. Le variabili ripetute devono avere lo stesso valore. Una query ground soddisfatta restituisce `Ok [[]]`, altrimenti `Ok []`. Un predicato sconosciuto restituisce `Ok []`; un'arità incompatibile con un predicato noto restituisce un errore con origine `Query`.

`explain db fact` restituisce `None` se il fatto è assente, oppure un albero finito. I fatti iniziali sono foglie anche se ottenibili da regole. Le premesse sono conservate nell'ordine degli atomi del corpo, comprese eventuali ripetizioni.

## Valutazione

Ogni round legge esclusivamente la base disponibile alla fine del round precedente. Le nuove conclusioni sono accumulate separatamente. Per ogni conclusione nuova si sceglie il candidato minimo per indice della regola e poi per tupla lessicografica di premesse. Le spiegazioni non vengono successivamente sostituite.

Le variabili sono locali: ogni applicazione di regola e ogni interrogazione parte da una sostituzione vuota. La valutazione termina perché non introduce nuove costanti, mantiene arità finite e inserisce ogni fatto una sola volta. Sono supportati anche predicati a zero argomenti. L'implementazione usa join per scansione, privilegiando semplicità e determinismo rispetto alle ottimizzazioni su grandi basi.
