# Servizio itinerari MirageOS

Il grafo viene incorporato all'avvio mediante `crunch`; modifica `data/trails.json` e ricompila per aggiornarlo. I collegamenti sono bidirezionali. Le chiusure sono locali alla richiesta. I totali devono rientrare negli interi OCaml della piattaforma.

## Dipendenze e compilazione

Servono OCaml 5.x, opam, MirageOS, dune, Lwt, Yojson, Uri, Cohttp, cohttp-mirage, mirage-stack e mirage-kv. Per il target Unix, in uno switch OCaml 5:

```sh
opam install mirage dune lwt yojson uri cohttp cohttp-mirage mirage-stack mirage-kv
mirage configure -t unix
make depend
make
```

Avvia l'eseguibile generato con le opzioni di rete appropriate all'ambiente Mirage/Unix. Il server ascolta sulla porta TCP 8080. Consulta `./hiking_routes --help` per le opzioni del target e configura l'interfaccia affinché sia raggiungibile dal client.

## Esempi

Sostituisci `HOST` con l'indirizzo raggiungibile dell'unikernel:

```sh
curl 'http://HOST:8080/route?from=A&to=C&metric=minutes'
curl 'http://HOST:8080/route?from=A&to=C&metric=meters&closed=e2'
```

La prima richiesta restituisce `{"nodes":["A","B","C"],"edges":["e1","e2"],"meters":2000,"minutes":40}`. La seconda restituisce HTTP 404 con `{"reason":"unreachable"}`. Per una località inesistente il motivo è `unknown_node`; parametri obbligatori assenti o metrica non valida producono HTTP 400.
