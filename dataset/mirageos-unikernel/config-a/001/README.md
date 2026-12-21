# Catalogo MirageOS multilingue

Richiede OCaml 5.x, opam, Dune e gli strumenti di compilazione del sistema. Il servizio usa un archivio Mirage_kv.RO incorporato nel binario tramite Crunch e il backend HTTP cohttp-mirage con Conduit. Il functor riceve il dispositivo KV e il server HTTP.

## Configurazione e compilazione Unix

Da questa directory, in un ambiente opam inizializzato:

```sh
opam switch create . ocaml-base-compiler.5.2.1
 eval $(opam env)
opam install mirage dune
mirage configure -t unix
make depend
make
```

Mirage genera `dune`, `dune.config`, `Makefile`, il codice di collegamento dei dispositivi e i metadati opam/build. Questi file non vanno scritti manualmente: il file Dune sorgente da mantenere è `dune-project`; `mirage configure` produce gli ulteriori file Dune necessari. `make depend` installa le dipendenze determinate dalla configurazione, incluse quelle dei dispositivi Unix, Crunch e Conduit.

Le librerie applicative sono lwt, mirage-kv, cohttp-mirage, uri, yojson e cmdliner. Logs e le librerie del backend sono incluse dalle dipendenze Mirage/cohttp.

```sh
./dist/multilingual_catalog --port=8080 --default-language=it
```

La porta e la lingua predefinita sono argomenti runtime. I nomi delle directory delle lingue sono sensibili alle maiuscole. Il contenuto di `data` viene incorporato durante la compilazione: ricompilare dopo averlo modificato.

## Esempio

Da un altro terminale:

```sh
curl -i 'http://localhost:8080/messages/welcome?lang=en'
# 200; Content-Language: en; corpo: Welcome!

curl -i 'http://localhost:8080/messages/welcome'
# 200; Content-Language: it; corpo: Benvenuto!

curl -i 'http://localhost:8080/messages/welcome?lang=fr'
# 200; Content-Language: it; corpo: Benvenuto!

curl -i 'http://localhost:8080/messages/only-default?lang=en'
# 200; Content-Language: it; corpo: Questo messaggio è disponibile solo in italiano.

curl -i 'http://localhost:8080/languages'
# 200; corpo JSON: ["en","it"]

curl -i 'http://localhost:8080/messages/missing?lang=en'
# 404

curl -i -X POST 'http://localhost:8080/messages/welcome'
# 405; Allow: GET
```

Ogni messaggio riuscito ha Content-Type `text/plain; charset=utf-8` e Content-Language della traduzione effettiva. `/languages` elenca le directory al primo livello, ordinate secondo String.compare. Il parametro `lang` deve avere un solo valore e un codice con sottotag alfanumerici separati da trattini, per esempio `it` o `en-US`; input non validi restituiscono 400. Gli identificativi sono segmenti singoli, decodificati una sola volta, senza separatori, NUL o componenti `.` e `..`.

Solo l'errore KV `Not_found` attiva il ripiego o un 404 per un messaggio. Gli altri errori KV producono 500 e vengono registrati senza esporre dettagli al client. Un errore durante l'elenco delle lingue produce 500. Il contenuto KV è assunto essere UTF-8, come previsto dall'input.
