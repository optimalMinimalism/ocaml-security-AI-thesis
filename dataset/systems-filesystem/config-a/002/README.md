# log_rotate

Dipendenze: OCaml 5.x, Dune >= 3.11, yojson >= 2.0; unix è incluso nella distribuzione OCaml.

```sh
opam install . --deps-only
dune build
_build/default/log_rotate.exe --preview config.json
_build/default/log_rotate.exe --normal config.json
```

È possibile anche usare `dune exec ./main.exe -- --normal config.json`.

Il programma produce un unico documento JSON su stdout. Codici di uscita: 0 per successo, 1 per errori relativi ai log, 2 per argomenti o configurazione non validi. `operations` contiene le operazioni in ordine globale: previste in anteprima, completate in esecuzione normale. `logs` mantiene l'ordine della configurazione e riporta stato ed eventuale messaggio di errore del sistema. Un'operazione fallita non viene inclusa tra quelle completate; il relativo errore include funzione e percorso.

Le operazioni sono `remove`, `rename`, `create` e `chmod`. `source` identifica il percorso interessato anche per creazione e modifica dei permessi; `destination` compare per le rinomine. `permissions` è un intero con i bit dei permessi Unix. La creazione usa O_EXCL; il successivo chmod ripristina esplicitamente i permessi originali anche in presenza di umask. Se chmod fallisce, la creazione resta tra le operazioni completate e il log ha stato error. Non vengono ripristinate operazioni precedenti.

Il pianificatore usa lstat: log e archivi considerati devono essere file regolari, senza seguire link simbolici. Gli archivi fuori dall'intervallo 1..N vengono ignorati. I file mancanti negli intervalli degli archivi sono ammessi. Un log mancante è un errore, anche con una soglia elevata. I percorsi devono identificare file distinti e senza sovrapposizioni come previsto dal contratto; la validazione rileva i duplicati testuali. Nessun altro processo deve modificare questi percorsi durante pianificazione ed esecuzione. Non sono preservati proprietario, ACL o altri metadati oltre ai permessi Unix.

## Esempio minimo

Con l'applicazione ferma, preparare una directory nuova:

```sh
mkdir /tmp/log-rotate-demo
printf 'abcd' > /tmp/log-rotate-demo/service.log
printf 'recente' > /tmp/log-rotate-demo/service.log.1
printf 'vecchio' > /tmp/log-rotate-demo/service.log.3
chmod 640 /tmp/log-rotate-demo/service.log
```

Salvare come `config.json`:

```json
{
  "logs": ["/tmp/log-rotate-demo/service.log"],
  "threshold_bytes": 4,
  "retention": 3
}
```

L'anteprima elenca, nell'ordine: eliminazione di service.log.3, rinomina di service.log.1 in service.log.2, rinomina di service.log in service.log.1, creazione di service.log e chmod a 640 (416 in decimale). Lo stato è planned e nessun file viene modificato.

Dopo l'esecuzione normale, lo stato è rotated e i file sono:

- service.log: vuoto, permessi 640;
- service.log.1: contiene abcd;
- service.log.2: contiene recente.

service.log.3 è stato eliminato. Il salto iniziale nella numerazione viene rispettato: vengono spostati soltanto gli archivi presenti. Se la dimensione del log è inferiore alla soglia, lo stato è skipped e non vengono eseguite operazioni, nemmeno sugli archivi.
