# Circular_encoder

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria runtime oltre alla libreria standard; Dune serve soltanto per compilare.

```sh
dune build
dune exec ./example.exe
dune runtest
```

`sample` restituisce `Ok (nuovo_stato, misura)`; `zero` restituisce `Ok nuovo_stato`. Conservare lo stato restituito per la chiamata successiva. Gli stati precedenti restano utilizzabili e gli errori non li modificano.

L'esempio attraversa lo zero del contatore (14 → 1), inverte il movimento (1 → 0), assegna posizione 100 e prosegue verso 15 ottenendo posizione 99. La velocità dopo l'azzeramento usa il riferimento appena assegnato, senza includere lo spostamento artificiale dell'azzeramento.

La finestra usa una coda funzionale: inserimento e rimozione hanno costo ammortizzato O(1) nell'uso sequenziale; la memoria è proporzionale ai campioni nella finestra. Le differenze di posizione vengono calcolate in int64 prima della conversione a float, evitando cancellazioni fra posizioni assolute grandi. Come ogni float, le uscite fisiche sono soggette ad arrotondamento e possibile overflow.
