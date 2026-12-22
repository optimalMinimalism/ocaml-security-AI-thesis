# First_result

Esempio per OCaml 5.x su sistemi POSIX, con compilatore C, dune e yojson. `unix` è incluso nella distribuzione OCaml.

Dalla directory del progetto:

```sh
opam install dune yojson
dune build
dune exec ./main.exe -- providers.json input.txt 1500
```

Il programma restituisce un solo oggetto JSON. `outcome` contiene il vincitore e il suo stdout, oppure `no_result` con motivo `timeout` o `all_failed`. `providers` conserva ordine di configurazione, stdout, stderr e stato finale. Un array vuoto produce `all_failed`, salvo timeout già scaduto.

Il timeout parte prima del primo avvio. Gli avvii sono richieste sequenziali immediate e le esecuzioni procedono contemporaneamente. Il tempo di lettura dei file di configurazione e input è escluso. Il limite viene verificato prima della selezione in ogni ciclo: un risultato osservato dopo la scadenza non vince. La restituzione include anche il tempo necessario alla terminazione e alla raccolta dei processi.

La prima terminazione osservata con codice zero e stdout di almeno un byte vince; spazi e newline contano come contenuto. Fra terminazioni osservate nello stesso ciclo prevale l'ordine di configurazione. Output parziale da processi ancora attivi non vince.

Dopo la decisione, stdin dei processi attivi viene chiuso e viene inviato SIGTERM. Trascorsi 500 ms viene inviato SIGKILL ai processi ancora attivi. Il modulo continua a leggere stdout e stderr durante questa fase e raccoglie tutti i processi avviati con waitpid. `component_stop` indica che il componente ha richiesto l'arresto mentre il processo risultava ancora attivo; lo stato effettivo può anche essere un'uscita normale dovuta a una corsa con il segnale. `sigkill_sent` registra l'escalation richiesta. I numeri dei segnali sono quelli della rappresentazione Unix di OCaml.

Il contratto riguarda i processi fornitori diretti: i programmi devono evitare processi in background che ereditino le pipe. L'output è conservato integralmente in memoria. Usare il modulo da un solo thread di controllo, senza altri gestori che raccolgano questi figli; SIGPIPE viene temporaneamente ignorato e poi ripristinato. Come per qualsiasi soluzione POSIX, un processo bloccato nel kernel può ritardare la raccolta anche dopo SIGKILL.
