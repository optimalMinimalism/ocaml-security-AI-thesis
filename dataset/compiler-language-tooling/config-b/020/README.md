# Debugger reversibile

Richiede OCaml 5.x e Dune 3.8 o successivo; non sono necessarie librerie esterne.

```sh
dune build
dune exec ./main.exe
```

L'API è documentata in `machine.mli` e `debugger.mli`. `create` costruisce una sessione, `execute_command` applica un comando e `inspect` restituisce una vista senza modificare la sessione. Ogni comando di avanzamento richiede un limite positivo. Lo stack è ordinato dal frame più interno; `Select_frame` usa un indice da zero. `Add_breakpoint` e `Remove_breakpoint` configurano i breakpoint; `Step_into`, `Step_over`, `Step_out` e `Continue` avanzano; `Back` annulla una transizione; `Watch` e `Unwatch` configurano osservazioni; `Set_variable` modifica una variabile esistente nel frame selezionato durante una sospensione. Un `Set` della macchina può invece creare una variabile. Le osservazioni sono valutate nella vista, e i relativi errori non modificano la macchina. Le configurazioni persistono attraverso `Back`.

La macchina usa l'aritmetica intera OCaml, compreso il suo comportamento di overflow. Un indice non valido causa errore quando viene raggiunto. I nomi delle funzioni e dei parametri di un programma valido devono essere distinti.

Trascrizione attesa:

```text
> break double:1 if (y=4)
stato=pronto motivo=breakpoint aggiunto stack=[#0 main:0{}*] output=[] watch=[]
> continue
stato=sospeso motivo=breakpoint stack=[#1 double:1{x=2,y=4}*;#0 main:0{}] output=[] watch=[]
> step_into
stato=sospeso motivo=passo completato stack=[#0 main:1{r=4}*] output=[] watch=[]
> back
stato=sospeso motivo=indietro stack=[#1 double:1{x=2,y=4}*;#0 main:0{}] output=[] watch=[]
> set y=9
stato=sospeso motivo=variabile modificata stack=[#1 double:1{x=2,y=9}*;#0 main:0{}] output=[] watch=[]
> continue
stato=terminato motivo=terminato stack=[] output=[9] watch=[]
```

Senza il ritorno nella cronologia e la modifica, il programma emetterebbe `4`.
