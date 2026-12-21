# Petri

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: soltanto la libreria standard. Dune è lo strumento di compilazione.

## Esecuzione

```sh
dune exec ./main.exe
```

L'esempio integrato contiene due posti di capacità 1 e la transizione `finish`:

```text
place pending capacity 1 initial 1;
place done capacity 1 initial 0;
transition finish consume {pending:1} produce {done:1};
```

Output:

```text
Nodo 0 (profondita 0): pending=1, done=0
Nodo 1 (profondita 1): pending=0, done=1
0 --finish--> 1
Nodi senza mosse: [1]
Cammino: Some [finish]
```

## API

```ocaml
let result =
  match Petri.parse source with
  | Error e -> Error e
  | Ok net ->
      Petri.explore net ~max_depth:1
        ~target:["pending", 0; "done", 1]
```

Le dichiarazioni dei posti precedono quelle delle transizioni. I nomi delle dichiarazioni sono globalmente univoci; le parole del DSL possono essere nomi nelle posizioni che richiedono un nome. Le mappe possono essere vuote. Un posto può comparire una volta in ciascuna delle due mappe della stessa transizione. Le quantità devono rientrare nell'intervallo `int` di OCaml. Non sono previsti commenti nel DSL.

Gli offset degli errori del sorgente sono indici di byte a partire da zero; gli errori sui parametri di esplorazione hanno `offset = None`.

La visita non si interrompe al raggiungimento dell'obiettivo. Le marcature sono riportate nell'ordine dei posti; la prima scoperta determina identificatore, profondità e predecessore minimo. A parità di lunghezza, il cammino segue l'ordine di dichiarazione delle transizioni. I nodi alla profondità limite sono controllati per le mosse abilitate, senza generare archi uscenti. Una transizione che lascia invariata la marcatura è comunque una mossa e, sotto il limite, genera un autoarco.

`Some []` indica che l'obiettivo è la marcatura iniziale; `None` indica che non è stato scoperto entro il limite. Il limite di profondità non impone un limite al numero di marcature: reti grandi possono richiedere molta memoria.
