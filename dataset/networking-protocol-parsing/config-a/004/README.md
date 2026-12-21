# Coap_datagram

Requisiti: OCaml 5.x e Dune >= 3.0. Il modulo usa soltanto la libreria standard OCaml; non richiede librerie esterne. Dune serve per la compilazione.

Eseguire dalla directory del progetto:

```sh
dune build
dune exec ./example.exe
```

Output:

```text
Versione=1 tipo=0 codice=1 ID=4660 token=aa
Opzione 11: "sensor"
Opzione 11: "temp"
Payload: "22.5"
```

L'interfaccia pubblica è in `coap_datagram.mli`. `parse` riceve una stringa contenente esattamente un datagramma, senza intestazioni UDP. Gli offset degli errori sono espressi in byte a partire da zero. Le stringhe conservano i byte originali, inclusi eventuali byte nulli.

Il marcatore 0xff è riconosciuto solo all'inizio di una nuova opzione. Nei token, nelle estensioni e nei valori delle opzioni è un byte ordinario. La fine del datagramma dopo il token o dopo un'opzione produce `payload = None`; il marcatore richiede almeno un byte successivo.
