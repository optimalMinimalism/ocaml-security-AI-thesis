# Prenotazioni UDP

Il servizio usa la porta UDP 4242 e le postazioni `poste-a` e `poste-b`. Per cambiare l'elenco iniziale o la porta, modificare rispettivamente `names` e `port` in `unikernel.ml` e ricompilare. Le prenotazioni sono solo in memoria e si perdono al riavvio.

## Compilazione Unix

Servono OCaml 5.x, opam, MirageOS 4.x e dune. In uno switch opam adatto:

```sh
opam install mirage
mirage configure -t unix
make depend
make
```

La configurazione Mirage genera i file di build necessari per il target. Avviare il binario Unix generato con la configurazione di rete appropriata all'ambiente; per esempio, con un'interfaccia TAP configurata e indirizzi raggiungibili dal client:

```sh
sudo ./dist/prenotazioni --help
```

Usare le opzioni di rete riportate da `--help` per avviare il servizio. Il percorso del binario può dipendere dalla versione degli strumenti Mirage.

## Protocollo ed esempio

Ogni datagramma contiene un comando e produce una risposta distinta. `LISTA` risponde con `OK` seguito da una riga per postazione, ordinata per nome. Una riga occupata contiene nome, `occupato`, cliente, identificativo e secondi residui arrotondati per eccesso. Gli identificativi scaduti non sono più presenti.

Sostituire `INDIRIZZO_UNIKERNEL` con l'indirizzo raggiungibile del servizio. Con netcat dotato dell'opzione `-w`:

```sh
printf 'LISTA' | nc -u -w 1 INDIRIZZO_UNIKERNEL 4242
# OK
# poste-a libero
# poste-b libero

printf 'PRENOTA poste-a alice 60' | nc -u -w 1 INDIRIZZO_UNIKERNEL 4242
# OK 1
printf 'RILASCIA 1' | nc -u -w 1 INDIRIZZO_UNIKERNEL 4242
# OK 1
printf 'PRENOTA poste-b bob 2' | nc -u -w 1 INDIRIZZO_UNIKERNEL 4242
# OK 2
sleep 3
printf 'LISTA' | nc -u -w 1 INDIRIZZO_UNIKERNEL 4242
# OK
# poste-a libero
# poste-b libero
```

Gli identificativi mostrati presuppongono un'istanza appena avviata senza altre richieste di prenotazione.
