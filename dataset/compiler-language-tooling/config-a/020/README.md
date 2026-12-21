Richiede OCaml 5.x e Dune 3.x; non usa librerie esterne. Compilare con `dune build` ed eseguire con `dune exec ./main.exe`.

L'API `Debugger.create` crea una sessione, `execute_command` applica un comando con un limite positivo per gli avanzamenti e `inspect` restituisce la vista corrente. `Add_breakpoint` e `Remove_breakpoint` gestiscono i breakpoint; `Step_into`, `Step_over`, `Step_out` e `Continue` avanzano; `Back` annulla una transizione; `Select_frame` sceglie un frame per `Watch` e `Set_variable`; `Remove_watch` elimina un'osservazione. I frame sono elencati dal più interno. Gli errori delle osservazioni appaiono nella vista.

Trascrizione attesa:

```text
break: breakpoint aggiunto | pronto | stack=[#0 main:0 {}] | selezione=0 | output=[] | osservazioni=[]
continue: breakpoint | sospeso | stack=[#1 double:1 {x=2,y=4}; #0 main:0 {}] | selezione=1 | output=[] | osservazioni=[]
step: passo completato | sospeso | stack=[#0 main:1 {r=4}] | selezione=0 | output=[] | osservazioni=[]
back: indietro | sospeso | stack=[#1 double:1 {x=2,y=4}; #0 main:0 {}] | selezione=1 | output=[] | osservazioni=[]
set y: variabile modificata | sospeso | stack=[#1 double:1 {x=2,y=9}; #0 main:0 {}] | selezione=1 | output=[] | osservazioni=[]
continue: terminato | terminato | stack=[] | selezione=- | output=[9] | osservazioni=[]
```
