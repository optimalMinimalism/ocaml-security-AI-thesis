# Definite_assignment

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml, incluse Set e Map. Dune è lo strumento di compilazione.

## Esecuzione

```sh
dune build
dune exec ./example.exe
dune runtest
```

Output dell'esempio:

```text
entry: IN={c} OUT={c}
exit: IN={c} OUT={c}
left: IN={c} OUT={c, x}
loop: IN={c} OUT={c}
right: IN={c} OUT={c}
exit:0: x non certamente assegnata
loop:0: x non certamente assegnata
```

`x` viene assegnata soltanto nel ramo `left`: il ramo `right` raggiunge il ciclo senza assegnarla. Entrambi i successori di ogni condizione sono considerati possibili.

## API e algoritmo

L'interfaccia pubblica è in `definite_assignment.mli`. Costruire un valore `program` e chiamare `Definite_assignment.analyze`.

`reachable` contiene gli identificatori raggiungibili. `facts` associa esclusivamente questi identificatori agli insiemi `assigned_in` e `assigned_out`. `diagnostics` è ordinata per blocco, posizione e variabile; ogni lettura ripetuta nella stessa posizione produce una sola diagnostica.

Dopo il calcolo della raggiungibilità, gli insiemi sono inizializzati all'universo delle variabili dichiarate. Iterazioni sincrone applicano l'intersezione degli OUT dei predecessori e la funzione di trasferimento del blocco fino alla stabilità. Per l'ingresso, l'intersezione include sempre anche l'insieme inizializzato esterno. La sequenza discendente su insiemi finiti termina al massimo punto fisso. Infine una scansione ordinata delle istruzioni controlla le letture prima di aggiungere ogni destinazione; il terminatore occupa la posizione pari al numero di istruzioni.

Si assumono rispettate le precondizioni dell'input specificate nell'interfaccia: identificatori univoci e tutti i riferimenti dichiarati. Un errore di assegnamento certo genera una diagnostica, senza interrompere la propagazione del controllo.
