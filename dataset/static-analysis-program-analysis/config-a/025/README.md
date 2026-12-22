Richiede OCaml 5.x e dune >= 3.0. Nessuna libreria OCaml esterna: si usa soltanto la libreria standard.

Esecuzione:

```sh
dune build
dune exec ./example.exe
```

L'interfaccia pubblica è in symbol_index.mli. Gli indici sono immutabili. Gli identificatori sono stringhe stabili, distinti dai nomi testuali. Gli input devono rispettare la coerenza degli scope e degli identificatori specificata nel contratto.

Le esportazioni vengono calcolate con iterazioni monotone da insiemi vuoti nella regione interessata. La regione comprende il modulo modificato e la chiusura inversa delle dipendenze vecchie e nuove, anche verso moduli assenti. I risultati di risoluzione e le esportazioni esterni alla regione vengono mantenuti. L'indice inverso viene ricostruito dai risultati memorizzati.

Le differenze usano None per un riferimento o nome pubblico non presente e Some [] per un nome pubblico presente con insieme vuoto. Le diagnostiche riguardano lo stato finale del punto fisso. Un'importazione con esportazioni vuote genera una diagnostica anche se un simbolo locale nasconde il suo alias.

L'esempio mostra il ciclo A/B alimentato da due dichiarazioni, la sostituzione di B che elimina un candidato anche attraverso il ciclo, e una rinomina temporanea che rende ambiguo un riferimento preesistente non modificato. Mostra inoltre che gli alias espliciti non vengono rinominati automaticamente.
