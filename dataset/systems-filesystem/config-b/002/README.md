# log_rotate

## Dipendenze e compilazione

OCaml 5.x, Dune >= 3.11, Yojson; `unix` è distribuita con OCaml.

```sh
opam install 'ocaml>=5.0' 'dune>=3.11' yojson
dune build
```

Il modulo pubblico è `Rotation.Log_rotation`, con pianificatore ed esecutore separati. Il CLI emette soltanto un documento JSON su stdout. Codici di uscita: 0 successo, 1 errore relativo ad almeno un log, 2 errore CLI/configurazione.

## Esempio minimo

L'applicazione che scrive i log deve essere ferma; nessun altro processo deve modificare log, archivi o directory durante pianificazione ed esecuzione.

```sh
mkdir -p /tmp/opencode/log-rotate-demo
printf 'abcdef\n' > /tmp/opencode/log-rotate-demo/service.log
printf 'precedente\n' > /tmp/opencode/log-rotate-demo/service.log.1
printf 'vecchissimo\n' > /tmp/opencode/log-rotate-demo/service.log.3
chmod 640 /tmp/opencode/log-rotate-demo/service.log
cat > example.json <<'JSON'
{
  "logs": ["/tmp/opencode/log-rotate-demo/service.log"],
  "threshold_bytes": 5,
  "retention": 3
}
JSON

dune exec ./log_rotate.exe -- --preview example.json
dune exec ./log_rotate.exe -- --normal example.json
```

Operazioni previste, in ordine:

1. Eliminazione di `service.log.3`.
2. Spostamento di `service.log.1` in `service.log.2`.
3. Spostamento di `service.log` in `service.log.1`.
4. Creazione di `service.log` vuoto, con permessi 0640.

Risultato: `service.log`, `service.log.1`, `service.log.2`; nessun `service.log.3`. Eventuali suffissi oltre 3 restano intatti.

`operations` contiene le operazioni pianificate in anteprima, oppure solo quelle completate in esecuzione normale. `logs` mantiene l'ordine della configurazione e riporta `planned`, `rotated`, `skipped` o `error`. Un errore di esecuzione include `failed_operation` e il messaggio del sistema. Le operazioni precedenti non vengono annullate; anche un'operazione fallita può avere effetti parziali, per esempio se `fchmod` fallisce dopo la creazione del file.

Il campo `source` identifica anche il percorso da creare per le operazioni `create`; `permissions` è un intero JSON in base dieci. I file log simbolici o non regolari sono rifiutati. Le dimensioni e la soglia sono rappresentate con int64; retention deve essere rappresentabile come int OCaml. Proprietario, ACL, attributi estesi e timestamp non vengono copiati. La configurazione deve rispettare l'assenza di sovrapposizioni richiesta, anche per percorsi equivalenti.
