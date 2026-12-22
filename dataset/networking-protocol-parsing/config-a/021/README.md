Richiede OCaml 5.x e Dune >= 3.0. Si usa soltanto la libreria standard OCaml: nessuna libreria esterna necessaria.

Esecuzione dalla directory del progetto:

```sh
dune exec ./example.exe
```

Risultato:

```text
Tag "label" = "ciao mondo"
Tag "flag": senza valore
Tag "empty" = ""
Tag "label" = "secondo"
Prefisso: "alice!u@host"
Comando: PRIVMSG
Parametro 0: "#ocaml"
Parametro 1: "Ciao, mondo!"
```

Il prefisso viene conservato senza il marcatore iniziale `:`. Il parametro finale perde soltanto il proprio marcatore `:`: spazi e valore vuoto vengono conservati. I tag mantengono ordine e duplicati; gli escape vengono decodificati solo nei valori dei tag.

Gli errori espongono `position`, indice di byte nella stringa originale, e `description`. Una posizione uguale alla lunghezza del corpo indica un elemento mancante alla fine della riga, prima dell'eventuale CRLF. Le chiavi dei tag accettano la forma `[+][vendor/]nome`, con lettere ASCII, cifre e trattini nel nome e anche punti nel vendor.
