# Coap_datagram

Requisiti: OCaml 5.x e Dune >= 3.0. Il modulo usa soltanto la libreria standard; nessuna libreria OCaml esterna.

Eseguire l'esempio:

```sh
dune exec ./example.exe
```

Output:

```text
Versione=1 tipo=0 codice=1 id=4660 token=""
Opzione 11: "sensors"
Opzione 11: "temp"
Payload: 22.5 C
```

API: `Coap_datagram.parse datagram`. Gli errori espongono `offset` e una variante strutturata `reason`, definiti nel file `.mli`. I valori binari sono conservati senza interpretazione o conversione testuale. In assenza di marcatore il payload è `None`; il marcatore finale senza byte successivi è un errore.
