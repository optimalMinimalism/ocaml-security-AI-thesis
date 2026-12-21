# Servizio prenotazioni

Il servizio usa OCaml 5.x, MirageOS 4.x, Lwt, Cstruct, mirage-stack, mirage-clock e mirage-time. Installare MirageOS e configurare un ambiente opam compatibile, quindi eseguire:

```sh
opam install mirage
mirage configure -t unix
make depend
make
```

Avviare l'eseguibile generato con le opzioni di rete Unix richieste dall'ambiente. L'elenco iniziale delle postazioni e la porta sono definiti in `unikernel.ml` come `names` e `port`; l'esempio usa `alfa`, `beta` e la porta UDP 4242.

Ogni datagramma contiene un comando. Ogni risposta è un datagramma. `LISTA` risponde con `OK` seguito da una riga per postazione, ordinata per nome: `nome libero` oppure `nome occupato cliente identificativo secondi_residui`. Il tempo residuo è arrotondato per eccesso. Un identificativo scaduto o già rilasciato è inesistente.

Esempio, inviando separatamente i datagrammi alla porta 4242:

```text
PRENOTA alfa anna 30  -> OK 1
LISTA                 -> OK\nalfa occupato anna 1 30\nbeta libero
RILASCIA 1            -> OK
PRENOTA beta luca 1   -> OK 2
```

Dopo almeno un secondo, `LISTA` riporta entrambe le postazioni libere e `RILASCIA 2` risponde `ERRORE identificativo inesistente`. Il valore residuo nell'esempio dipende dal tempo trascorso tra le richieste.
