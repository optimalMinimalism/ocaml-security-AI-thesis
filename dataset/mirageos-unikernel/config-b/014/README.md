# Risponditore SNTP IPv4

Il servizio accetta richieste NTPv4 client e mantiene contatori cumulativi in memoria. `Server.stats server` restituisce uno snapshot: `received` conta tutti i datagrammi consegnati al listener, `ignored` quelli non validi e `sent` gli invii conclusi con successo. Gli errori di invio non sono conteggiati come pacchetti ignorati. Conservare il valore `server` nell'unikernel per consultare le statistiche in seguito.

La conversione dell'epoca NTP usa i 32 bit inferiori dei secondi; per interpretare il timestamp nell'intervallo 2020–2035 si usa l'era NTP 0. La frazione viene troncata prima al nanosecondo. La configurazione richiede porta 1–65535, stratum 1–15, precision tra -128 e 127 e identificatore di esattamente quattro byte.

## Dipendenze e compilazione Unix

Con OCaml 5.x e opam installati:

```sh
opam install mirage mirage-stack mirage-clock lwt cstruct dune
mirage configure -t unix
make depend
make
```

La configurazione di rete Unix dipende dall'ambiente Mirage e può richiedere un'interfaccia TAP e privilegi appropriati. Avviare il binario generato con le opzioni di rete mostrate da `./sntp_unikernel --help`. La porta predefinita è 123; a seconda dell'ambiente può richiedere privilegi. Per usare un'altra porta, modificare `config.port` in `unikernel.ml` e ricompilare.

## Client

```sh
dune exec ./client/client.exe -- 192.0.2.10 123
```

Sostituire l'indirizzo con quello IPv4 effettivo dell'unikernel. Il client verifica versione, modalità e originate e stampa i quattro timestamp della risposta. SNTP qui non autentica le risposte; usare una rete fidata.
