# Valorizzazione FIFO

Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne oltre alla libreria standard di OCaml. Da questa directory eseguire:

```sh
dune exec ./esempio.exe
```

Risultato atteso:

```text
Articolo A
  scarico sequenza 3: 800 centesimi
    lotto 1: 5 x 100 = 500
    lotto 2: 2 x 150 = 300
  diminuzione inventariale sequenza 4: 150 centesimi
    lotto 2: 1 x 150 = 150
  residuo lotto 2: 1 x 150
  costo consumi: 950; valore scorte: 150 centesimi
```

I lotti a quantità zero non vengono conservati. Uno scarico a quantità zero è riportato come consumo ordinario senza prelievi. Gli importi sono int64 e si assume che tutti i valori e totali calcolati rientrino in int64; la giacenza per articolo deve rientrare in int.
