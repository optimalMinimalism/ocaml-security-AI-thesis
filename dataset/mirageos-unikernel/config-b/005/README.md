# Orchestratore MirageOS

Stato esclusivamente in memoria, perso al riavvio. Identificativi da 1, indici da 0. Le creazioni rispondono sempre con una fotografia iniziale `queued`; lo scheduler può iniziare immediatamente dopo. GET e DELETE restituiscono 200; POST /control restituisce 200. L'annullamento durante HTTP restituisce `running` con `cancel_requested: true` fino alla conclusione della richiesta.

## Compilazione Unix

Usare OCaml 5.x e Mirage 4.x con il target Unix disponibile (`-t unix`; richiede un host Linux e un'interfaccia TAP). Le dipendenze applicative sono dichiarate in config.ml. Mirage genera inoltre le dipendenze specifiche del target.

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install mirage dune
mirage configure -t unix
make depend
make build
```

Il binario risultante è `dist/lab_dispatcher`. `mirage configure` genera o aggiorna `dune`, `dune.build`, i file di configurazione Dune del target, `main.ml`, `key_gen.ml`, Makefile e manifesti di dipendenze: non modificarli manualmente. Il file dune fornito è il punto di inclusione iniziale e può essere sovrascritto dal configuratore.

Librerie: lwt, cohttp, cohttp-lwt, cohttp-mirage, mirage-stack, mirage-time, tcpip, cstruct, ipaddr, uri, yojson, oltre ai dispositivi selezionati da Mirage. Il server usa il dispositivo `cohttp_server` collegato tramite conduit allo stack Mirage; il client HTTP/1.1 usa direttamente lo stesso dispositivo TCP Mirage, con framing delle risposte, connessioni separate e chiusura garantita. Non usa socket Unix, DNS o client esterni. I ritardi usano `Mirage_time.S.sleep_ns`.

## Esempio locale con K=1

Configurare una TAP raggiungibile dall'utente che esegue il binario:

```sh
sudo ip tuntap add dev tap0 mode tap user "$USER"
sudo ip addr add 10.0.0.1/24 dev tap0
sudo ip link set tap0 up
```

In tre terminali:

```sh
python3 example/lab.py --port 9000
```

```sh
./dist/lab_dispatcher --network=tap0 --ipv4=10.0.0.2/24 \
  --port=8080 --concurrency=1
```

```sh
python3 example/demo.py --api http://10.0.0.2:8080 \
  --lab http://10.0.0.1:9000/deliver
```

Eseguire l'esempio con processi appena avviati. Il laboratorio risponde 503 al primo tentativo di ciascun body e 200 ai successivi. La dimostrazione inserisce due lavori durante la sospensione, riprende gli avvii, osserva il ritentativo del primo e il secondo ancora queued, sospende di nuovo e verifica che il primo completi comunque. Infine riprende il secondo e lo annulla durante HTTP.

Riepilogo finale atteso: total=2, active=0, succeeded=1, cancelled=1, tutti gli altri conteggi zero. Il primo lavoro conserva due tentativi e HTTP 200; il secondo un tentativo e HTTP 503, ma stato cancelled. Per annullare invece immediatamente un lavoro in attesa, inviare DELETE mentre è queued o waiting_retry.

Non vengono applicati timeout impliciti alle consegne: come richiesto, il laboratorio deve terminare ogni richiesta con risposta o errore di trasporto. La memoria dei lavori e dei corpi resta allocata per tutta la durata del processo. Questa API di laboratorio non include autenticazione né limiti di ammissione; esporla soltanto su una rete fidata.
