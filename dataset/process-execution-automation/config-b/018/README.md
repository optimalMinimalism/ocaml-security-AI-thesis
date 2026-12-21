# Cli_cases

Dipendenze: OCaml 5.x, dune >= 3.8, yojson e unix. Con opam: `opam install dune yojson` (unix è distribuita con OCaml).

Dalla radice del progetto:

```sh
dune build
_dune_unused= # nessuna variabile necessaria
_build/default/main.exe _build/default/example_program.exe examples/cases.json
```

Il file dei casi contiene un array JSON. I percorsi dei file sono relativi alla directory corrente. Gli argomenti dopo il percorso JSON sono comuni a tutti i casi e precedono quelli specifici. Il rapporto è scritto su stdout; lo stato dell'eseguibile è 0 se tutti i casi passano, 1 se almeno uno fallisce o non è eseguibile, 2 per errori globali di configurazione. Il confronto non considera stderr. La modalità `trim_trailing_spaces` elimina soltanto spazi e tabulazioni alla fine di ogni riga e conserva i newline.

La libreria espone `Cli_cases.run_suite` e i tipi nella relativa interfaccia. Non sono previsti timeout o limiti alla quantità di output: usare programmi fidati e terminanti. Durante l'esecuzione della suite il gestore SIGPIPE del processo chiamante viene temporaneamente modificato; evitare chiamate concorrenti che modificano segnali. Il rapporto JSON usa stringhe per stdout e stderr: per interoperabilità JSON i programmi collaudati dovrebbero produrre UTF-8 valido.
