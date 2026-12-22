# Macchina reversibile OCaml

Richiede OCaml 5.x e Dune >= 3.0; nessuna libreria esterna.

```sh
dune build
dune exec ./main.exe
```

## API

`Machine.create : program -> string -> int list -> Machine.t` costruisce la macchina. `Machine.step` effettua una transizione immutabile. Gli array del programma sono copiati alla creazione.

`Debugger.create : Machine.program -> string -> int list -> Debugger.t` crea una sessione mutabile isolata.

`Debugger.execute_command : Debugger.t -> Debugger.command -> Debugger.view` esegue un comando e restituisce stato, stack, posizione, output, frame selezionato, osservazioni, motivo e conteggio delle istruzioni.

`Debugger.inspect : Debugger.t -> Debugger.view` legge la vista senza registrare comandi. `Debugger.transcript` restituisce un riepilogo testuale deterministico dei comandi, arresti, output e osservazioni. Le viste conservano i dettagli dello stack; per conservarle basta raccogliere i risultati di `execute_command` anziché ignorarli come nell'esempio.

Comandi:

- `Add_breakpoint` aggiunge o sostituisce un breakpoint per funzione/indice; la condizione è opzionale. `Remove_breakpoint` lo elimina. Il controllo avviene prima dell'istruzione.
- `Advance (Into, limite)` esegue una istruzione; `Over` supera una chiamata; `Out` esce dal frame corrente; `Continue` prosegue. Tutti rispettano breakpoint e limite positivo.
- `Watch (etichetta, espressione)` aggiunge/sostituisce un'osservazione; `Unwatch` la elimina. Gli errori delle osservazioni sono valori della vista, non errori della macchina.
- `Select_frame id` sceglie un frame per osservazioni e modifiche. Lo stack è ordinato dal frame più interno; ogni transizione e `Back` selezionano nuovamente quello più interno.
- `Set_local (nome, valore)` modifica una variabile già esistente solo in stato sospeso.
- `Back` annulla una istruzione, una transizione a errore o una modifica. `Inspect` produce una vista registrata nella trascrizione.

Gli interi hanno la semantica degli `int` OCaml. Gli indici partono da zero. Un salto fuori dal corpo viene rilevato al successivo tentativo di esecuzione in quella posizione, come anche la caduta oltre l'ultima istruzione. Un tentativo che produce errore conta come una transizione nel budget del comando. Il raggiungimento di un obiettivo di step o della terminazione ha precedenza sul limite dopo l'ultima istruzione.

Le sospensioni per breakpoint e limite non aggiungono cronologia. Una ripresa salta una volta il controllo nella medesima posizione e nel medesimo frame; anche una diagnostica della condizione concede questa ripresa, permettendo di correggere una variabile o superare il punto. Il token di ripresa è conservato negli snapshot. `Back` ripristina esattamente lo stato di esecuzione precedente: se ripristina `Ready`, eseguire un avanzamento fino a una sospensione prima di modificare variabili. Breakpoint e watch persistono. Non esiste redo: gli snapshot rimossi da `Back` sono definitivamente scartati.

## Esempio e trascrizione attesa

`main.ml` chiama `double(3)`, incontra il breakpoint condizionale con `x=6`, termina con output `[6]`, poi annulla il ritorno iniziale, l'emissione e il ritorno della funzione chiamata. Il terzo `Back` ripristina la sospensione nel chiamato. La modifica di `x` a 9 produce quindi un ramo della storia con output `[9]`.

```text
break double:1 => breakpoint added; output=[]
continue 20 => breakpoint double:1; output=[]
continue 20 => terminated 6; output=[6]
back => restored; output=[6]
back => restored; output=[]
back => restored; output=[]
set x=9 => local modified; output=[]
continue 20 => terminated 9; output=[9]
```
