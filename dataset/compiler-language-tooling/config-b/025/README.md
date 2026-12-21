# Type_session

Richiede OCaml 5.x e Dune >= 3.0. Usa soltanto la libreria standard di OCaml; nessuna libreria aggiuntiva.

Esecuzione dell'esempio e dei suoi controlli:

```sh
dune exec ./main.exe
```

`main.ml` costruisce direttamente gli AST. Dichiara `id`, interroga la coppia `(id 1, id true)`, tenta una dichiarazione con autoapplicazione, oscura `id` con un intero e annulla quest'ultima dichiarazione.

Risultati principali:

```text
Declare id : forall 'a. ('a -> 'a)
Query : forall []. (int * bool)
Errore [56,59) applicazione: tipo ricorsivo implicito: 'a e ('a -> 'b)
Declare id : forall []. int
Undo : id
```

Ogni report contiene anche tutti i binding globali visibili, ordinati alfabeticamente. Dopo l'ultimo Undo torna `id : forall 'a. ('a -> 'a)`.

Per l'uso incrementale, creare `empty ()` e passare la sessione restituita da `execute` al comando successivo. `run` parte sempre da una sessione vuota. Le sessioni sono persistenti: quelle precedenti restano utilizzabili.

Gli intervalli sono offset semiaperti forniti dal chiamante. I vincoli di applicazione e condizionale riportano l'intervallo del rispettivo nodo AST. I tipi nelle diagnostiche condividono la stessa rinominazione canonica; ogni schema dei report ha invece una rinominazione indipendente. `forall [].` indica uno schema senza variabili quantificate.

La visita e l'unificazione procedono da sinistra a destra. Nel condizionale il vincolo booleano viene controllato subito dopo la condizione; il vincolo fra i rami dopo averli inferiti entrambi. Nell'applicazione si inferiscono prima funzione e argomento, poi si controlla il vincolo di funzione.
