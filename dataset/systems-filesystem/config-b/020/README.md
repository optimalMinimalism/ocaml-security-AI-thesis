# Text_archive

Richiede OCaml 5.x, dune 3.x, Yojson e la libreria Unix distribuita con OCaml. Per esempio: `opam install dune yojson`. Compilare con `dune build`. L'archivio deve trovarsi fuori dalla directory dei documenti; il genitore della directory dell'archivio deve già esistere. I documenti devono rimanere invariati durante ogni aggiornamento. È ammessa una sola invocazione alla volta.

Esempio (da una shell nella directory del progetto):

```sh
mkdir -p demo-docs
printf 'Ciao mondo ciao\n' > demo-docs/a.txt
printf 'Altro mondo\n' > demo-docs/b.txt
dune exec ./main.exe -- init demo-docs demo-index
dune exec ./main.exe -- begin-update demo-index
dune exec ./main.exe -- step demo-index 2
dune exec ./main.exe -- publish demo-index
dune exec ./main.exe -- search demo-index all ciao mondo
printf 'Ciao nuovo mondo\n' > demo-docs/a.txt
printf 'Nuovo documento\n' > demo-docs/c.txt
dune exec ./main.exe -- begin-update demo-index
dune exec ./main.exe -- step demo-index 1
dune exec ./main.exe -- status demo-index
dune exec ./main.exe -- step demo-index 1
dune exec ./main.exe -- publish demo-index
dune exec ./main.exe -- search demo-index any nuovo mondo
```

`retry ARCHIVIO` rimette in attesa tutti i file falliti; `cancel ARCHIVIO` annulla l'aggiornamento. Le risposte sono JSON. Il file `archive.json` contiene catalogo, indice, progresso e messaggi degli errori per file; viene sostituito mediante rename dopo ogni operazione che modifica lo stato. Il numero `expected` conta i file nuovi o modificati da leggere, non quelli invariati o rimossi. Le ricerche tokenizzano gli argomenti con le stesse regole dei documenti e restituiscono anche i conteggi zero per le parole assenti nella modalità `any`.
