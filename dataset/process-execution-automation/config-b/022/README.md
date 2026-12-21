# Editor session

Dipendenze: OCaml 5.x, Dune 3.x, Stdlib e Unix. Non sono necessarie librerie OCaml esterne.

Da un terminale, compila ed esegui l'esempio con un editor installato, ad esempio:

```sh
dune build
dune exec ./demo.exe -- vi
```

Il programma dimostrativo accetta il percorso dell'eseguibile come primo argomento e usa `vi` se non viene specificato. Per passare argomenti all'editor dal proprio programma, usare `Editor_session.edit` con `~args:[...]`; il percorso temporaneo viene aggiunto come ultimo argomento. `editor` deve indicare un eseguibile, non una riga di comando della shell.

Il risultato contiene separatamente l'esito della sessione e l'eventuale errore di rimozione. Il testo viene letto solo dopo un'uscita con codice zero. L'editor eredita stdin, stdout e stderr del processo chiamante, che devono essere collegati al terminale per un uso interattivo.
