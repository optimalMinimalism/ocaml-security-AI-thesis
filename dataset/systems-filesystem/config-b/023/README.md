# Distributor

Richiede OCaml 5.x e Dune >= 3.0. Usa soltanto Stdlib e Unix, entrambe distribuite con OCaml; nessuna libreria esterna.

## Compilazione

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0.0'
dune build
```

## Esempio minimo

Dalla radice del progetto, usando una cartella `esempio` non ancora esistente:

```sh
mkdir -p esempio/ingresso
printf 'A\n' > esempio/ingresso/a.txt
printf 'B\n' > esempio/ingresso/b.txt
printf 'C\n' > esempio/ingresso/c.txt

dune exec distributor -- preview esempio/ingresso 0 esempio/postazione1 esempio/postazione2
dune exec distributor -- execute esempio/ingresso 0 esempio/postazione1 esempio/postazione2
```

L'anteprima non crea le destinazioni. Indicando con `ROOT` il percorso assoluto del progetto, stampa:

```text
"ROOT/esempio/ingresso/a.txt" -> "ROOT/esempio/postazione1/a.txt"
"ROOT/esempio/ingresso/b.txt" -> "ROOT/esempio/postazione2/b.txt"
"ROOT/esempio/ingresso/c.txt" -> "ROOT/esempio/postazione1/c.txt"
```

L'esecuzione crea le due destinazioni e stampa:

```text
"ROOT/esempio/ingresso/a.txt" -> "ROOT/esempio/postazione1/a.txt" : spostato; prossimo indice=1
"ROOT/esempio/ingresso/b.txt" -> "ROOT/esempio/postazione2/b.txt" : spostato; prossimo indice=0
"ROOT/esempio/ingresso/c.txt" -> "ROOT/esempio/postazione1/c.txt" : spostato; prossimo indice=1
Indice di ripresa: 1
```

Per il lotto successivo usare indice `1` e mantenere lo stesso ordine delle destinazioni.

## Comportamento

- Vengono considerati solo file regolari direttamente nell'ingresso, ordinati con `String.compare`: confronto lessicografico per byte, indipendente dalla lingua.
- Sottocartelle e collegamenti simbolici nell'ingresso vengono ignorati tramite `Unix.lstat`.
- Le destinazioni vengono normalizzate in percorsi assoluti risolvendo gli antenati esistenti. Sono rifiutati duplicati, coincidenze con l'ingresso, indici non validi e destinazioni esistenti che non siano cartelle.
- Un errore di validazione o di enumerazione produce `Error` senza iniziare gli spostamenti. Durante l'esecuzione, gli errori relativi ai singoli file vengono registrati e la distribuzione continua.
- Qualsiasi oggetto già presente al percorso finale, inclusi directory e link pendenti, produce `Conflict`. Il turno avanza esclusivamente dopo il successo di `Unix.rename`. L'anteprima, invece, presume tutti i successi.
- Con ingresso vuoto l'esecuzione restituisce una lista vuota e l'indice iniziale invariato.
- Gli spostamenti richiedono lo stesso filesystem. Non sono previsti copia alternativa, rollback o rimozione delle cartelle create dopo un errore.
- È necessario evitare modifiche concorrenti alle directory coinvolte. Unix.rename può sovrascrivere una destinazione comparsa dopo il controllo: con le sole API richieste il controllo preventivo e lo spostamento non sono atomicamente indivisibili.

Il comando termina con codice `0` in caso di successo, `1` per errori o conflitti, `2` per sintassi non valida. L'API restituisce comunque tutti gli esiti e l'indice finale dopo errori per file.
