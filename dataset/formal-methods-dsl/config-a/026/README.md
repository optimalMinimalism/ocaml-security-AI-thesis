# Datalog in OCaml

Requisiti: OCaml 5.x e Dune >= 3.0. La libreria usa esclusivamente la libreria standard; non servono librerie esterne.

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./example.exe
```

L'esempio stampa la base materializzata, le risposte `Destination = "b"` e `Destination = "c"`, quindi:

```text
Spiegazione di reach(a, c):
reach("a", "c") [regola 1]
  reach("a", "b") [regola 0]
    edge("a", "b") [iniziale]
  edge("b", "c") [iniziale]
```

`materialize ~facts ~rules ~query:goal ()` valida insieme fatti, regole e interrogazione e restituisce tutti gli errori prima di valutare. Il parametro opzionale `query` permette anche di materializzare senza interrogazione. `query db goal` valida ed esegue un singolo atomo; `explain db fact` restituisce una spiegazione oppure `None`. Gli errori delle regole e dei fatti riportano indici da zero, quelli dell'interrogazione l'origine `Query`. L'arità di riferimento è quella della prima occorrenza, visitando fatti, regole (testa e corpo), poi interrogazione.

Ogni round usa una fotografia immutabile della base precedente. Per ciascun fatto nuovo viene conservata la derivazione con indice di regola minimo, poi con lista di premesse lessicograficamente minima nell'ordine del corpo. L'ordine dei fatti confronta prima il predicato, poi gli argomenti con `String.compare`. Le spiegazioni fanno riferimento solo a fatti di round precedenti e sono quindi finite; i fatti iniziali restano foglie.

Le sostituzioni contengono una sola associazione per variabile, ordinate per nome; le risposte sono insiemi ordinati lessicograficamente. Un'interrogazione ground soddisfatta restituisce `Ok [[]]`, altrimenti `Ok []`. Sono supportati anche predicati di arità zero.

Il dominio attivo è finito: non vengono create nuove costanti, quindi il calcolo termina anche con regole ricorsive. Questa implementazione privilegia la semplicità: i join esaminano i fatti disponibili e le spiegazioni restituite espandono gli eventuali sottoalberi condivisi.
