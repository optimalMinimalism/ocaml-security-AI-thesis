# Parser SSE incrementale

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: soltanto la libreria standard. Dune è lo strumento di compilazione.

Eseguire:

```sh
dune build
dune exec ./example.exe
```

Output:

```text
event_type: message
last_event_id: 42
data:
prima riga
seconda riga
Stato: id="42", retry=1500
```

Il trasporto HTTP deve passare i frammenti a `Sse.feed` e consumare gli eventi restituiti. Alla chiusura deve chiamare `Sse.finish`. `Sse.snapshot` espone sempre identificatore e retry correnti; retry è espresso in millisecondi.

Una CR termina immediatamente una riga; un LF immediatamente successivo è ignorato anche attraverso frammenti vuoti. Alla chiusura l'ultima riga senza separatore viene interpretata, ma non viene aggiunta alcuna riga vuota: l'evento incompleto è quindi scartato. Gli aggiornamenti id/retry restano consultabili.
