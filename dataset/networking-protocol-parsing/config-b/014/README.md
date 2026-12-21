# Sip_headers

Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne, soltanto la libreria standard OCaml.

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./example.exe
```

Il parser richiede CRLF nelle righe del blocco iniziale. Il resto viene restituito integralmente, senza applicare Content-Length.
