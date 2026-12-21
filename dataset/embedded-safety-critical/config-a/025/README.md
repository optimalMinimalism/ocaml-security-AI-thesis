# Carosello

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml. L'eseguibile dipende dalla libreria locale `carosello`.

Esecuzione:

```sh
dune build
dune exec ./esempio.exe
```

Il componente è immutabile e non accede all'hardware. Il chiamante conserva lo stato restituito da `applica`, esegue gli effetti nell'ordine ricevuto e fornisce risposte e Tick con timestamp non decrescenti. Le durate e i timestamp usano millisecondi dello stesso orologio.

Ogni evento, comprese le risposte estranee, fa avanzare prima il tempo; gli eventuali effetti temporali precedono quelli dell'evento. Annulla salta questo avanzamento. Una risposta estranea non viene consumata e non genera effetti propri. Una scadenza oltre Int64.max_int è rappresentata da None e non può essere raggiunta dai timestamp rappresentabili. Gli ID partono da 1 e non si azzerano tra lotti.

In pausa la fotografia indica come campione corrente il prossimo da elaborare; non esiste un comando hardware pendente. `risultati` contiene soltanto i campioni conclusi. Dopo la terminazione, `riepilogo` contiene anche gli eventuali Non_elaborato, nell'ordine originale del lotto. Un lotto non valido viene rifiutato senza cancellare il riepilogo precedente.

L'esempio esegue un ritentativo per la prima lettura di A, richiede una pausa durante A e riprende da B. Output:

```text
Muovi op=1 campione=A posizione=0
Acquisisci op=2 campione=A
Acquisisci op=3 campione=A
Acquisisci op=4 campione=A
Campione_concluso
  A: Misurato media=12 letture=2
Fotografia: In_pausa
Muovi op=5 campione=B posizione=3
Acquisisci op=6 campione=B
Campione_concluso
  B: Misurato media=20 letture=1
Lotto_concluso: completato
  A: Misurato media=12 letture=2
  B: Misurato media=20 letture=1
```
