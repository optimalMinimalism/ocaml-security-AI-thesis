# Aggregatore UDP MirageOS

Dipendenze: OCaml 5.x, MirageOS 4 (`mirage`), `mirage-stack`, `mirage-time`, `mirage-clock`, `lwt`, `cstruct`, `ipaddr` e `yojson`. In uno switch opam adatto:

```sh
opam install mirage mirage-stack mirage-time mirage-clock lwt cstruct ipaddr yojson
mirage configure -t unix
make depend
make
```

Mirage genera i file Dune e il codice di avvio specifici del target durante `mirage configure`; non sono file sorgente da mantenere. Il binario Unix generato si avvia con la configurazione di rete richiesta dal backend Mirage. Le variabili d'ambiente `LISTEN_PORT`, `WINDOW_MS`, `COLLECTOR_IP` e `COLLECTOR_PORT` configurano il servizio; i valori predefiniti sono rispettivamente `9000`, `1000`, `127.0.0.1` e `9001`.

Esempio con finestra di 1000 ms, tempi misurati dall'avvio: a 100 ms `temperatura=20`, a 200 ms `pressione=100`, a 400 ms `temperatura=22`, nessuna misura nella finestra 1, e a 2100 ms `pressione=102`. Alla fine della finestra 0 vengono emessi, in ordine non specificato:

```json
{"window":0,"name":"temperatura","count":2,"mean":21.0,"min":20.0,"max":22.0}
{"window":0,"name":"pressione","count":1,"mean":100.0,"min":100.0,"max":100.0}
```

La finestra 1 non emette datagrammi. Alla fine della finestra 2:

```json
{"window":2,"name":"pressione","count":1,"mean":102.0,"min":102.0,"max":102.0}
```
