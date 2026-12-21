# Aggregatore UDP MirageOS

Implementazione per OCaml 5.x e Mirage 4.10.x, con target Unix tramite rete socket. I parametri applicativi sono argomenti runtime Cmdliner.

## Dipendenze e compilazione

Servono opam, un compilatore C e le dipendenze di sistema richieste da Zarith. Su Debian/Ubuntu: build-essential, pkg-config e libgmp-dev.

Dalla directory del progetto:

```sh
opam switch create . ocaml-base-compiler.5.2.1
 eval $(opam env)
opam install 'mirage>=4.10.0 & <4.11.0' 'dune>=3.16' opam-monorepo
mirage configure -t unix
make depend
make
```

Mirage risolve le dipendenze dichiarate in config.ml, comprese lwt, mirage-stack, mirage-time, mirage-clock, cstruct, ipaddr, yojson, zarith, cmdliner e logs, oltre alle implementazioni Unix della rete e dei clock.

`config.ml`, `settings.ml` e `unikernel.ml` sono sorgenti mantenuti manualmente. `dune` e `dune-project` sono inclusi come file di raccordo: Mirage può riscriverli. `dune.config`, `dune.build`, gli altri file di configurazione Dune, `main.ml`, gli eventuali moduli generati, Makefile, file opam, lockfile e directory mirage/ sono prodotti da `mirage configure` o dai successivi passi di build; non vanno scritti manualmente. Prima di configure, gli include del file dune non esistono ancora: eseguire prima `mirage configure`, non `dune build`.

## Avvio

```sh
./dist/lab_aggregator --ipv4-only=true --listen-port=9000 --window-ms=1000 --collector-ip=127.0.0.1 --collector-port=9001
```

L'indirizzo del collettore deve essere IPv4. Le porte devono essere comprese fra 1 e 65535. La durata deve essere un intero positivo rappresentabile in nanosecondi con un int64 positivo.

Il tempo zero viene acquisito durante start, subito prima della registrazione del listener. Una misura ricevuta al tempo monotono relativo t appartiene alla finestra floor(t / durata). Il timestamp è quello all'ingresso del callback UDP: lo stack Mirage non espone qui un timestamp hardware o del kernel. Gli intervalli sono [inizio, fine).

Timer e ricezione fanno avanzare lo stesso stato senza sospensioni Lwt. Se il timer viene eseguito in ritardo, una ricezione fa chiudere prima la vecchia finestra; gli indici saltano automaticamente le finestre vuote. Il timer usa confini calcolati rispetto all'origine, evitando deriva cumulativa. La consegna effettiva dei riepiloghi dipende dalla schedulazione e dalla rete UDP.

Il parser accetta decimali con segno, punto ed esponente, per esempio -2, .5, 21.5 e 1e3. Non accetta spazi, newline, NaN, infiniti, numeri esadecimali o nomi vuoti. Ogni datagramma contiene esattamente una misura. I valori sono convertiti in binary64; conversioni non finite sono scartate. I nomi possono iniziare con una cifra.

La somma è mantenuta esattamente con Zarith sui valori binary64 ricevuti, evitando overflow della somma e cancellazione numerica. La media è ottenuta dal rapporto esatto somma/conteggio e convertita in binary64. Anche il conteggio è arbitrariamente grande. Gli indici delle finestre sono int64 non negativi; il tempo trascorso deve restare rappresentabile in un int64 positivo.

I riepiloghi vengono accodati e inviati da un solo worker. Gli errori di invio vengono registrati, senza ritentare. UDP non garantisce consegna né ordine al destinatario. Non sono imposti limiti al numero di metriche o alla coda: la memoria necessaria dipende dal traffico e dalla velocità del collettore.

## Esempio minimo

Con durata 1000 ms, assumere questi istanti relativi di ingresso nel callback:

| Tempo | Datagramma |
| --- | --- |
| 100 ms | temperatura=20 |
| 200 ms | pressione=1000 |
| 700 ms | temperatura=24 |
| 800 ms | pressione=1004 |
| [1000, 2000) ms | nessuna misura |
| 2100 ms | temperatura=22 |
| 2200 ms | pressione=1002 |

Alla chiusura della finestra 0 vengono emessi due datagrammi:

```json
{"window":0,"name":"pressione","count":2,"mean":1002.0,"min":1000.0,"max":1004.0}
{"window":0,"name":"temperatura","count":2,"mean":22.0,"min":20.0,"max":24.0}
```

Alla chiusura della finestra 1 non viene emesso alcun datagramma. Alla chiusura della finestra 2:

```json
{"window":2,"name":"pressione","count":1,"mean":1002.0,"min":1002.0,"max":1002.0}
{"window":2,"name":"temperatura","count":1,"mean":22.0,"min":22.0,"max":22.0}
```

Ogni riga rappresenta un datagramma distinto; il suo payload non comprende il newline. L'ordine delle proprietà JSON e la rappresentazione testuale dei numeri non sono significativi.

Per inviare una misura manualmente su Linux con netcat:

```sh
printf 'temperatura=21.5' | nc -u -w 1 127.0.0.1 9000
```
