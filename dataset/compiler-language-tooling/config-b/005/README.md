# Compilatore incrementale OCaml

Richiede OCaml 5.x e dune >= 3.0. Nessuna libreria esterna al runtime standard.

```sh
opam install 'ocaml>=5.0' 'dune>=3.0'
dune build
dune runtest
dune exec ./demo.exe
```

L'API pubblica è in `incremental_compiler.mli`. Gli stati sono immutabili: si possono conservare e riutilizzare anche per creare rami indipendenti.

```ocaml
open Incremental_compiler

let s1, initial = build empty [
  Set ("A", "export let x : int = 1");
  Set ("B", "import A\nexport let y : int = A.x + 1")
]
let s2, updated = build s1 [Set ("A", "export let x : int = 2")]
(* updated.recompiled = ["A"]; updated.reused = ["B"] *)
```

Il dimostrativo completo usa due moduli ed esegue:

| Passo | Ricompilati | Riutilizzati | Falliti | Rimossi |
|---|---|---|---|---|
| Iniziale | A, B | | | |
| Modifica privata di A | A | B | | |
| Nuovo export di A | A, B | | | |
| Rimozione di A | | | B | A |
| Ripristino di A | A, B | | | |

B fallisce dopo la rimozione perché ha un proprio errore di grafo: importazione mancante. Un eventuale dipendente di B senza propri errori sarebbe invece bloccato.

## Organizzazione

- `syntax.ml`: lexer, parser per riga, vincoli di dichiarazione.
- `graph.ml`: importazioni mancanti, componenti fortemente connesse e ordinamento topologico deterministico. La ricerca tramite raggiungibilità privilegia semplicità per piccoli grafi.
- `typecheck.ml`: controllo dei tipi, interfacce ordinate, istruzioni simboliche.
- `incremental_compiler.ml`: applicazione delle modifiche, cache e classificazione.
- `compiler_types.ml`: rappresentazioni condivise.

Ogni compilazione rianalizza sintassi e grafo. Il controllo dei tipi e la generazione vengono saltati per moduli validi con testo e interfacce importate strutturalmente uguali. La cache corrente contiene soltanto risultati validi; tutti i sorgenti vengono conservati, inclusi quelli falliti e bloccati.

Con una dipendenza non valida la sua interfaccia viene trattata come sconosciuta, non come vuota. Il controllo continua a diagnosticare errori locali dimostrabili senza quell'interfaccia; non segnala esportazioni mancanti su interfacce indisponibili. Gli errori propri hanno precedenza sul blocco.

Gli interi simbolici sono stringhe decimali non negative, senza limite di grandezza imposto dall'intero macchina. Le istruzioni sono in ordine di valutazione postfix; i caricamenti importati conservano modulo e nome, senza incorporare valori.
