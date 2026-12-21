# Type_session

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il codice usa soltanto la libreria standard OCaml.

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./main.exe
```

Gli intervalli sono offset sorgente semiaperti `[start_offset,end_offset)`, forniti dal chiamante insieme agli AST. Non occorre un parser.

L'esempio esegue cinque comandi:

1. Dichiara `id` con schema `forall ['a]. ('a -> 'a)`.
2. Interroga la coppia `(id 1, id true)`, ottenendo `forall []. (int * bool)`.
3. Tenta di dichiarare `bad = fun x -> x x`: restituisce una diagnostica di tipo ricorsivo implicito, con origine applicazione e intervallo `[49,52)`. L'ambiente conserva soltanto `id`.
4. Dichiara `id = 7`, oscurando lo schema precedente con `forall []. int`.
5. Annulla l'ultima dichiarazione e ripristina `id : forall ['a]. ('a -> 'a)`.

Ogni report contiene l'esito e tutti i binding globali visibili, ordinati alfabeticamente. Anche gli schemi monomorfi mostrano esplicitamente la lista vuota dei quantificatori. Le diagnostiche condividono la rinomina canonica tra i due tipi coinvolti, per mantenerne visibili le relazioni.

`empty ()` crea una sessione indipendente. `execute session command` restituisce una nuova sessione e un report; la sessione originale resta utilizzabile. `run commands` elabora una lista a partire da una sessione vuota. La cronologia contiene esclusivamente dichiarazioni riuscite; query ed errori non vi aggiungono elementi.
