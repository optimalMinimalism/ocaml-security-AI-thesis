# Valorizzazione FIFO

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: viene utilizzata soltanto la libreria standard. Dune serve esclusivamente per la compilazione.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune build
dune exec ./esempio.exe
dune runtest
```

L'interfaccia pubblica si trova in `valorizzazione_fifo.mli`. Gli importi sono centesimi `int64`; le quantità sono `int`. I valori complessivi devono rientrare in `int64`, come previsto dal contratto. Anche una giacenza aggregata superiore a `max_int` è gestita senza sommarla in un `int`.

La funzione è pura e non restituisce risultati parziali in caso di errore. Verifica quantità e costi non negativi e unicità globale delle sequenze durante l'elaborazione ordinata. I riepiloghi sono ordinati per codice articolo. Gli scarichi di quantità zero hanno un consumo ordinario vuoto a costo zero; le rettifiche senza variazione non generano nulla. Ogni carico, anche nullo, crea un lotto distinto; un lotto nullo può essere eliminato quando viene attraversato da uno scarico. Le rettifiche in aumento creano soltanto il lotto relativo alla differenza positiva.

## Esempio

L'eseguibile passa intenzionalmente i movimenti fuori ordine. L'ordine contabile è:

1. Carico di 5 unità a 100 centesimi.
2. Carico di 4 unità a 150 centesimi.
3. Scarico di 7 unità: 5 dal primo lotto e 2 dal secondo.
4. Rettifica a 1 unità: diminuzione di 1 unità dal secondo lotto. Il costo indicato di 999 centesimi non viene usato perché non vi è un aumento.

Output atteso:

```text
Articolo A
  Movimento 3: scarico, costo=800 cent
    Lotto 1: 5 x 100 = 500 cent
    Lotto 2: 2 x 150 = 300 cent
  Movimento 4: diminuzione inventariale, costo=150 cent
    Lotto 2: 1 x 150 = 150 cent
  Residuo lotto 2: 1 x 150 cent
  Costo scarichi: 800 cent
  Costo diminuzioni: 150 cent
  Costo totale consumi: 950 cent
  Valore finale: 150 cent
```
