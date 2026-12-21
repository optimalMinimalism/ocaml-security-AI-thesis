Richiede OCaml 5.x, Dune 3.x e la libreria Unix distribuita con OCaml. Nessuna libreria esterna è necessaria.

Eseguire `dune exec ./example.exe` dalla directory del progetto. Il file `merged.log` conterrà:

```text
1	avvio A
2	evento A
2	evento B
3	fine B
```

Le statistiche contano le righe lette, incluse quelle non valide; le righe esportate e fuori intervallo contano solo righe valide. In caso di errore, le statistiche descrivono lo stato raggiunto e `lines_written` conta le righe complete scaricate sul file. Un errore di scrittura può lasciare anche una riga incompleta. Gli input e l'output devono restare distinti durante l'esecuzione.
