# Distributor

Richiede OCaml 5.x e Dune >= 3.0. Usa soltanto Stdlib e Unix, entrambe distribuite con OCaml; Unix viene collegata esplicitamente tramite Dune. Non servono librerie esterne.

Compilazione:

```sh
opam install . --deps-only
 dune build
```

Esempio minimo, da eseguire una volta in una directory di progetto pulita:

```sh
mkdir -p esempio/ingresso
printf 'Documento A\n' > esempio/ingresso/a.txt
printf 'Documento B\n' > esempio/ingresso/b.txt
printf 'Documento C\n' > esempio/ingresso/c.txt

dune exec ./main.exe -- preview esempio/ingresso 0 esempio/postazione1 esempio/postazione2
dune exec ./main.exe -- execute esempio/ingresso 0 esempio/postazione1 esempio/postazione2
```

Indicando con `/progetto` il percorso assoluto del progetto, l'anteprima stampa:

```text
"/progetto/esempio/ingresso/a.txt" -> "/progetto/esempio/postazione1/a.txt" [destinazione=0]
"/progetto/esempio/ingresso/b.txt" -> "/progetto/esempio/postazione2/b.txt" [destinazione=1]
"/progetto/esempio/ingresso/c.txt" -> "/progetto/esempio/postazione1/c.txt" [destinazione=0]
```

L'anteprima non crea le postazioni. L'esecuzione le crea e stampa:

```text
"/progetto/esempio/ingresso/a.txt" -> "/progetto/esempio/postazione1/a.txt" [destinazione=0] : spostato; prossimo indice=1
"/progetto/esempio/ingresso/b.txt" -> "/progetto/esempio/postazione2/b.txt" [destinazione=1] : spostato; prossimo indice=0
"/progetto/esempio/ingresso/c.txt" -> "/progetto/esempio/postazione1/c.txt" [destinazione=0] : spostato; prossimo indice=1
Indice di ripresa: 1
```

La distribuzione successiva deve ricevere indice iniziale `1`. Senza file, l'indice restituito coincide con quello iniziale.

Se `postazione1/a.txt` esiste già prima dell'esecuzione, `a.txt` produce un conflitto e resta nell'ingresso. Il turno resta `0`: `b.txt` viene quindi assegnato alla postazione 1, e, se riesce, `c.txt` alla postazione 2. Gli altri errori di spostamento seguono la stessa regola. Gli esiti mantengono l'ordine lessicografico dei nomi sorgente, confrontati con `String.compare`.

Le cartelle devono trovarsi sullo stesso filesystem. Durante preview ed execute nessun altro processo deve modificare ingresso o destinazioni: con la sola `Unix.rename` il controllo preventivo di esistenza non può garantire protezione contro scritture concorrenti. Una destinazione esistente viene rilevata tramite `lstat`, includendo collegamenti simbolici interrotti. Le sottocartelle e tutti i collegamenti simbolici direttamente nell'ingresso vengono ignorati.

Le cartelle create prima di uno spostamento fallito rimangono presenti. Gli errori iniziali di configurazione o lettura interrompono l'operazione prima degli spostamenti; quelli incontrati durante il singolo spostamento vengono registrati e l'elaborazione continua.

Il programma termina con codice `0` in caso di successo, `1` quando almeno un file ha prodotto un conflitto o errore, `2` per uso non valido o errore iniziale.
