# Client SSE incrementale

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa soltanto la libreria standard. Dune è lo strumento di compilazione.

Eseguire l'esempio:

```sh
dune exec ./example.exe
```

Output:

```text
event_type: message
last_event_id: 42
data:
prima riga
seconda riga
```

L'esempio divide un separatore CRLF tra due chiamate a `feed`. Ogni chiamata restituisce soltanto gli eventi completati durante quella chiamata. `Sse.snapshot parser` espone l'identificatore e il retry corrente in millisecondi, anche dopo `finish`.

Un CR completa immediatamente la riga; l'eventuale LF successivo viene ignorato anche quando arriva nel frammento seguente. Alla chiusura vengono scartati la riga ancora priva di separatore e l'evento ancora privo di riga vuota conclusiva.
