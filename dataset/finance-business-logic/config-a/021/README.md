# Valorizzazione FIFO

Richiede OCaml 5.x e Dune >= 3.0. Il modulo usa esclusivamente la libreria standard; Dune serve per compilare. Non sono necessarie librerie OCaml esterne.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./main.exe
```

L'interfaccia pubblica è in `valorizzazione_fifo.mli`:

```ocaml
Valorizzazione_fifo.elabora movimenti
```

Restituisce `Ok riepiloghi` oppure `Error errore`, senza risultati parziali. Le sequenze devono essere univoche globalmente. Quantità e costi negativi sono segnalati come errori. I riepiloghi sono ordinati per articolo; i dettagli seguono l'ordine contabile. Gli importi sono espressi in centesimi e devono rientrare in `int64`, incluse le somme. Il modulo non richiede che la quantità aggregata dei lotti rientri in un singolo `int`.

Ogni carico crea un lotto identificato dalla sua sequenza, anche quando la quantità è zero. Uno scarico di quantità zero produce un evento con costo zero e nessun prelievo. Una rettifica invariata non produce eventi. Un aumento inventariale crea soltanto il lotto della differenza positiva; una diminuzione produce un consumo distinto dagli scarichi ordinari. Il costo indicato nella rettifica viene usato esclusivamente per gli aumenti.

L'esempio passa deliberatamente movimenti fuori ordine. Acquista 10 unità a 100 centesimi e 5 a 150; scarica 12 unità, attraversando entrambi i lotti. La rettifica successiva riduce la giacenza da 3 a 2: consuma un'altra unità del secondo lotto al costo storico di 150 centesimi.

Output atteso:

```text
Articolo A
  Movimento 3: scarico, costo 1300 cent
    Lotto 1: 10 x 100 = 1000 cent
    Lotto 2: 2 x 150 = 300 cent
  Movimento 4: diminuzione inventariale, costo 150 cent
    Lotto 2: 1 x 150 = 150 cent
  Residuo lotto 2: 2 x 150 = 300 cent
  Totale scarichi: 1300 cent
  Totale diminuzioni: 150 cent
  Totale consumi: 1450 cent
  Valore finale: 300 cent
```
