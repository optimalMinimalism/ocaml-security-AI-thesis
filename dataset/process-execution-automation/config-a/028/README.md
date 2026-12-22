# Cli_cases

Richiede OCaml 5.x, dune >= 3.11 e yojson >= 2.0. La libreria unix è inclusa nella distribuzione OCaml.

Dalla directory del progetto:

```sh
opam install . --deps-only
dune build
dune exec bin/main.exe -- example/cases.json ./_build/default/example/echo_tool.exe
```

Il comando stampa su stdout un rapporto JSON con due casi superati. Eventuali argomenti dopo il percorso del programma sono argomenti comuni, anteposti agli argomenti specifici di ciascun caso. I percorsi dei file nel JSON sono relativi alla directory del JSON; il percorso del programma è risolto dalla directory corrente, oppure tramite PATH quando privo di directory.

Uso dalla libreria:

```ocaml
let run () =
  match Cli_cases.load_cases "example/cases.json" with
  | Error message -> failwith message
  | Ok cases ->
      let report = Cli_cases.run_suite
        ~program:"./_build/default/example/echo_tool.exe"
        ~common_args:[] cases in
      Yojson.Safe.pretty_to_channel stdout (Cli_cases.report_to_json report)
```

Ogni caso usa un processo nuovo. Il file di ingresso viene aperto come stdin del processo; il descrittore del genitore viene chiuso dopo l'avvio e il figlio riceve EOF al termine del contenuto. stdout e stderr vengono drenati contemporaneamente tramite select, evitando il blocco causato da una pipe piena. stderr non modifica l'esito.

Il confronto è sui byte. trim_trailing_spaces elimina soltanto spazi ASCII e tabulazioni prima di ogni LF e alla fine del contenuto. Conserva ogni LF: `ciao` e `ciao\n` rimangono differenti. Un CR resta significativo.

Un caso è passed se stdout e codice coincidono; è failed per differenze o terminazione tramite segnale; è not_executable per errori di lettura, avvio o acquisizione. La suite prosegue in tutti questi casi. Un documento JSON illeggibile o con schema errato produce invece un errore globale prima dell'esecuzione.

Il rapporto contiene stdout e stderr come stringhe UTF-8, oppure null se i byte non sono UTF-8 validi. stdout_hex e stderr_hex contengono sempre tutti i byte originali in esadecimale. I numeri dei segnali seguono la rappresentazione di Unix in OCaml sulla piattaforma corrente.

Codici di uscita dell'esecutore: 0 se tutti i casi sono superati; 1 se almeno un caso fallisce o non è eseguibile; 2 per uso errato o errore nel documento dei casi. Una suite vuota ha conteggi nulli e restituisce 0.

Non è previsto un timeout: un programma che non termina, o un suo discendente che mantiene aperte le pipe di output, può mantenere la suite in attesa. I programmi vengono eseguiti con ambiente e directory corrente ereditati; questo esecutore non fornisce isolamento.
