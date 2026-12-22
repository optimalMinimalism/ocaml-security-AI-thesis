# Inventario strumenti

Richiede OCaml 5.x, Dune 3 e Yojson su un sistema Unix.

```sh
opam install . --deps-only
 dune exec tool-inventory -- example.json report.json
```

Adattare i percorsi di example.json alle installazioni locali. Il programma viene eseguito direttamente, senza shell e senza ricerca nel PATH. Un percorso relativo del programma viene risolto rispetto alla directory di lavoro configurata; una directory di lavoro relativa viene risolta rispetto alla directory dell'eseguibile chiamante.

La configurazione è un array JSON. Ogni oggetto richiede name, program, args, cwd e version_stream (stdout oppure stderr).

Tool_inventory.run riceve una configurazione tipizzata e restituisce il rapporto nello stesso ordine. Le esecuzioni sono sequenziali; stdout e stderr di ogni processo vengono letti contemporaneamente. La versione è la prima riga non vuota dello stream scelto, con spazi iniziali e finali rimossi. Gli stream completi sono conservati senza modifiche, anche in caso di uscita con codice diverso da zero.

Il rapporto è un array di oggetti con name, version, stdout, stderr e outcome. outcome contiene kind e il relativo code, signal o message. Un fallimento di chdir o exec produce launch_failed e version null; un processo che termina con codice 127 dopo un avvio riuscito produce exited con code 127. Un fallimento non interrompe gli strumenti successivi. I numeri dei segnali sono quelli restituiti da Unix in OCaml.

L'eseguibile restituisce 0 quando il rapporto viene scritto, anche se alcuni strumenti falliscono; 1 per errori di configurazione o scrittura; 2 per argomenti CLI errati.

Gli output sono accumulati in memoria. Non è previsto un timeout: un processo che non termina, oppure un discendente che mantiene aperti i pipe, può mantenere il rilevamento in attesa. Usare configurazioni attendibili e comandi informativi finiti. Per rappresentare gli stream come stringhe JSON interoperabili, i comandi devono emettere testo UTF-8.
