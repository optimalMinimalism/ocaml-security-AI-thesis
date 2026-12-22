# Debugger reversibile

Richiede OCaml 5.x e Dune >= 3.0. Usa soltanto la libreria standard; Dune è lo strumento di compilazione.

```sh
dune build
dune exec ./main.exe
```

`Machine.create` costruisce la macchina dall'AST. `Debugger.create ~limit funzioni ~entry ~arguments` crea una sessione immutabile. `Debugger.execute_command sessione comando` restituisce la nuova sessione e una vista completa; conservare la sessione restituita per il comando successivo. `Debugger.inspect sessione` restituisce la stessa vista senza eseguire istruzioni. Le firme e i tipi pubblici sono nei file `.mli`.

Comandi:

- `Add_breakpoint`, `Remove_breakpoint`, `Clear_breakpoints`: configurano un breakpoint per posizione, sostituendone l'eventuale condizione precedente. Sono ammessi breakpoint pendenti su funzioni o indici non ancora raggiunti; gli indici negativi sono errori di comando.
- `Step_into`: una istruzione; `Step_over`: una istruzione oppure l'intera chiamata; `Step_out`: fino all'uscita dal frame corrente; `Continue`: fino a breakpoint, errore, termine o limite.
- `Back`: annulla una istruzione, una transizione a errore o una modifica locale. Non conserva un ramo futuro da riprodurre.
- `Select_frame id`: seleziona un frame per ID, visibile nella vista. `Watch (etichetta, espressione)` aggiunge o sostituisce un'osservazione; `Unwatch` la elimina. Gli errori delle osservazioni appaiono nei risultati senza modificare la macchina.
- `Set_local (nome, valore)`: modifica una variabile già esistente nel frame selezionato, quando la macchina è pronta o sospesa. Per creare una variabile il programma usa `Set`.

Le variabili sono locali; gli interi usano l'aritmetica nativa OCaml. Il chiamante resta sulla posizione di Call fino al Return del chiamato. Le condizioni dei breakpoint si valutano sempre nel frame più interno. Una diagnostica nella condizione arresta prima dell'istruzione e viene rivalutata alla ripresa; soltanto un breakpoint effettivamente scattato abilita il salto del controllo una volta. Modificare una variabile dopo un breakpoint mantiene questo salto, mentre Back lo azzera.

Il controllo dei breakpoint precede l'esecuzione di ogni istruzione. Dopo aver raggiunto l'obiettivo di uno step il comando termina subito; una posizione appena raggiunta sarà controllata al comando successivo. Alla frontiera del budget, un breakpoint presente ha precedenza sul motivo limite. Il contatore comprende la transizione a errore; un errore o una terminazione hanno precedenza sul limite. Arresti per breakpoint e limite non aggiungono cronologia. Back ripristina anche lo stato Ready/Suspended originario, l'output e il contatore degli ID: gli ID sono distinti nei frame e nelle creazioni di ciascun ramo di esecuzione; un ramo abbandonato può riutilizzare ID. Configurazione e trascrizione restano nella sessione.

L'esempio esegue double(3), emette 6, annulla Emit e Return, modifica x a 5 e riprende. L'output precedente viene rimosso dalla cronologia: l'output finale della macchina è [10]. La stampa seguente appartiene esclusivamente all'eseguibile dimostrativo; Emit conserva interi nello stato.

Trascrizione attesa:

```text
break double:0 if (2<x) => state=ready pos=main:0 stack=[#0:main:0{}] selected=0 output=[] watches=[] history=0 stop=configured
continue => state=suspended pos=double:0 stack=[#1:double:0{x=3};#0:main:0{}] selected=1 output=[] watches=[] history=1 stop=breakpoint(double:0)
step_out => state=suspended pos=main:1 stack=[#0:main:1{answer=6}] selected=0 output=[] watches=[] history=2 stop=completed(1)
step_into => state=suspended pos=main:2 stack=[#0:main:2{answer=6}] selected=0 output=[6] watches=[] history=3 stop=completed(1)
back => state=suspended pos=main:1 stack=[#0:main:1{answer=6}] selected=0 output=[] watches=[] history=2 stop=back
back => state=suspended pos=double:0 stack=[#1:double:0{x=3};#0:main:0{}] selected=1 output=[] watches=[] history=1 stop=back
set x=5 => state=suspended pos=double:0 stack=[#1:double:0{x=5};#0:main:0{}] selected=1 output=[] watches=[] history=2 stop=modified
continue => state=suspended pos=double:0 stack=[#1:double:0{x=5};#0:main:0{}] selected=1 output=[] watches=[] history=2 stop=breakpoint(double:0)
continue => state=terminated:10 pos=- stack=[] selected=- output=[10] watches=[] history=5 stop=ended(10)
```
