# Risponditore SNTP IPv4

Il servizio usa la porta UDP 123, stratum 2, precisione -20 e identificatore `LOCL`. Modificare la chiamata a `Sntp.config` in `unikernel.ml` per cambiare questi valori. `Server.stats server` restituisce uno snapshot cumulativo; il servizio registra i contatori ogni 60 secondi. I pacchetti ricevuti includono anche quelli ignorati; un errore di invio non incrementa il contatore delle risposte.

Con OCaml 5 e MirageOS 4 installati tramite opam, configurare e compilare il target Unix:

```sh
opam install mirage
mirage configure -t unix
make depend
make
```

Avviare l'eseguibile generato con le opzioni di rete appropriate all'ambiente (`./sntp --help`). La porta 123 può richiedere privilegi; per una prova senza privilegi impostare ad esempio `~port:8123` in `unikernel.ml` e ricompilare.

Compilare ed eseguire il client su un host che possa raggiungere l'indirizzo IPv4 del servizio:

```sh
ocamlc -o client unix.cma client.ml
./client 192.0.2.10 8123
```

Il client stampa i campi NTP originate, receive e transmit come secondi e frazione a 32 bit. I secondi NTP sono rappresentati modulo 2^32: nel 2036 inizia una nuova era NTP; per le date richieste 2020–2035 si usa l'era zero.
