# First_result

Implementazione per OCaml 5.x su sistemi POSIX, con `unix`, `yojson`, Dune e un compilatore C. I programmi vengono eseguiti direttamente con `execv`, senza shell e senza ricerca in PATH; i percorsi relativi sono relativi alla directory corrente.

## Esempio

Dalla directory del progetto:

```sh
opam install . --deps-only
 dune build
 dune exec ./main.exe -- providers.json input.txt 1500
```

Il fornitore rapido vince normalmente; quello lento viene arrestato e il suo output parziale compare nella diagnostica. Per provare la scadenza:

```sh
dune exec ./main.exe -- providers.json input.txt 20
```

## API

```ocaml
let result =
  First_result.run
    ~timeout_ms:1500
    ~input:"Testo da elaborare\n"
    [{ First_result.name = "rapido";
       program = "./_build/default/provider_fast.exe";
       args = [] }]
let json = First_result.result_to_json result
```

## Semantica

- Tutti gli avvii sono effettuati senza attendere la conclusione degli altri. Il timer monotono parte prima del primo avvio, includendo quindi il tempo di creazione dei processi.
- Stdin, stdout, stderr e il canale che segnala gli errori di exec sono gestiti con pipe; le estremità del genitore sono non bloccanti. Questo evita il deadlock quando un fornitore scrive mentre riceve il testo.
- Ogni ciclo legge gli output e osserva le terminazioni con `waitpid(WNOHANG)`. Tra i successi osservati nello stesso ciclo prevale l'ordine dell'array di configurazione. Anche soli spazi costituiscono stdout non vuoto.
- Se il deadline è già scaduto al controllo del ciclo, prevale `timeout`: non si accettano nuovi vincitori. La raccolta finale può durare oltre il deadline per consentire SIGTERM, i 500 ms di grazia e il reap dopo SIGKILL.
- Prima di fermare i rimanenti viene ripetuto il controllo delle terminazioni. `natural` indica una terminazione osservata prima della richiesta di arresto; `stopped` indica che il componente ha richiesto SIGTERM, anche se il processo poteva già essere in uscita. Lo stato effettivo di `waitpid` è sempre incluso.
- `start_error` distingue gli errori di creazione/exec da un programma avviato correttamente che termina con codice 127. Gli errori di configurazione o del componente producono invece l'oggetto CLI `error` e codice d'uscita 2.
- Sono gestiti e raccolti i processi diretti, non interi alberi di discendenti. Alla loro terminazione si raccoglie l'output immediatamente disponibile e si chiudono le pipe: i fornitori non devono delegare l'output a discendenti che sopravvivono al processo principale.
- L'output è conservato integralmente in memoria; usare fornitori fidati con output limitato e testuale UTF-8. Non è previsto un limite di memoria o una sandbox.
- `run` modifica temporaneamente la gestione process-wide di SIGPIPE: non eseguire chiamate concorrenti e non installare contemporaneamente altri gestori SIGPIPE. Il programma chiamante deve avere aperti i descrittori standard e non deve raccogliere questi figli da altri thread o gestori SIGCHLD.
