# Esempio Room

Richiede OCaml 5.x, dune 3.x e Lwt con `lwt.unix`. Per esempio, con opam:

```sh
opam install dune lwt
```

Eseguire:

```sh
dune exec ./main.exe
```

Le operazioni sulla sala devono essere invocate nello stesso dominio Lwt. L'esempio assegna quattro posti, mette in attesa un gruppo di tre, rilascia la prima prenotazione e chiude la sala mentre un gruppo di quattro è in attesa.
