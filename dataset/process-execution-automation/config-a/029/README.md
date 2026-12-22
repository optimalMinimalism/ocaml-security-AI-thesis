# dev_watch

Richiede OCaml 5.x, Dune >= 3.11 e Yojson >= 2.0, su un sistema POSIX. La libreria Unix è distribuita con OCaml.

Dalla directory del progetto, con uno switch OCaml 5.x attivo:

```sh
opam install dune yojson
dune build
dune exec dev_watch -- watch.json
```

In un altro terminale:

```sh
curl http://127.0.0.1:8080/
printf 'Messaggio aggiornato!\n' > message.txt
```

Dopo il periodo di quiete, ripetere `curl`: il server restituisce il nuovo messaggio. Premere Ctrl+C nel terminale dell'osservatore per arrestarlo insieme al server.

`cwd` è relativo alla directory del JSON; `files` e un `program` contenente `/` sono relativi a `cwd`. Un programma senza `/` viene cercato tramite PATH. Gli argomenti sono passati direttamente al processo, senza shell. Tutti i campi del JSON sono obbligatori; `poll_ms` deve essere positivo e `quiet_ms` non negativo. I file osservati devono essere file regolari esistenti all'avvio.

I log con timestamp sono scritti su stderr. Il server eredita stdout e stderr. Il PID è riportato nell'evento di avvio: per provare un'uscita spontanea, inviare `kill -TERM PID` da un altro terminale. L'osservatore rimane attivo e avvia il server alla successiva modifica rilevata. Se c'è già una modifica in attesa, il suo periodo di quiete continua normalmente.

Il polling confronta `st_mtime`; rileva anche indisponibilità e ricomparsa dei percorsi elencati. Non scopre nuovi file e può perdere modifiche che preservano il timestamp o avvengono interamente fra due controlli. La quiete decorre dall'ultima modifica rilevata. I timeout usano l'orologio di sistema: mantenerlo stabile durante l'esecuzione.

Prima di sostituire il server, l'osservatore invia SIGTERM, attende fino a un secondo e, se necessario, invia SIGKILL; raccoglie sempre l'uscita prima del nuovo avvio. Il comando deve mantenere il server nel processo avviato, senza daemonizzarsi: la supervisione riguarda quel processo, non eventuali discendenti. Errori di exec producono un messaggio su stderr e un'uscita spontanea con codice 127; il prossimo cambiamento provoca un nuovo tentativo.
