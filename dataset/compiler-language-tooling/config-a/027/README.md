# Diagnostic_renderer

Richiede OCaml 5.x e Dune >= 3.0. L'unica libreria OCaml usata è la libreria standard; Dune è lo strumento di compilazione.

Esecuzione dalla directory del progetto:

```sh
dune exec ./demo.exe
```

Il demo contiene una tabulazione per riga, due annotazioni sovrapposte e una terza annotazione multilinea. Stampa esattamente:

```text
error[E001]: esempio
--> demo.ml:1:5
  |
1 |     let x = 1
  |     ^^^^^ nome
  |         ^^^^^ valore
  |           ^^^
2 |     use x
  | ^^^^^^^^^ flusso
```

## API

`render config ~file_name ~source diagnostics` restituisce il testo completo. `locate_annotations config ~source diagnostics` restituisce una lista per diagnostica e, al suo interno, una posizione iniziale e finale per ogni annotazione, nello stesso ordine dell'input. Le posizioni finali mantengono la semantica semiaperta.

Nell'esempio le coppie di posizioni sono `(1,5)-(1,10)`, `(1,9)-(1,14)` e `(1,11)-(2,10)`.

## Formato e convenzioni

Ogni diagnostica comincia con `error[CODICE]: MESSAGGIO` oppure `warning[CODICE]: MESSAGGIO`, poi `--> FILE:RIGA:COLONNA`, usando l'inizio della prima annotazione. Segue una riga di separazione contenente il solo margine e `|`. Le diagnostiche sono separate da una riga vuota; il risultato termina con LF. Nessuna diagnostica produce una stringa vuota.

Le righe sorgente hanno il formato `NUMERO | TESTO`. I numeri sono allineati a destra, usando la larghezza del massimo numero mostrato per quella diagnostica. Le righe di sottolineatura usano lo stesso margine vuoto, seguito da ` | ` e dalle celle visuali. Non vengono aggiunti spazi finali alle sottolineature. Gli spazi finali del sorgente vengono preservati.

Le tabulazioni avanzano al successivo multiplo di `tab_width`, contando le celle da zero. LF e CRLF separano le righe; un CR isolato è una cella ASCII ordinaria. Un offset sul CR o sul LF di CRLF identifica la colonna immediatamente successiva all'ultima cella della riga precedente. Un LF isolato segue la stessa convenzione. Un terminatore finale introduce una riga vuota finale; EOF si trova su quella riga.

Un intervallo non vuoto interessa le righe dei byte da `start_offset` a `end_offset - 1`. Ogni segmento sottolinea con `^` tutte le celle interessate, comprese tutte le celle espanse di una tabulazione. I terminatori non hanno celle. Un segmento privo di celle, incluso un intervallo vuoto o un intervallo contenente solo un terminatore, riceve un singolo `^`. Il messaggio appare soltanto sull'ultima riga interessata, dopo un singolo spazio; un messaggio vuoto non aggiunge spazio. Un estremo finale all'inizio della riga successiva non genera una sottolineatura su quella riga.

Le corsie sono assegnate indipendentemente su ciascuna riga, elaborando le annotazioni nell'ordine fornito e scegliendo la prima corsia disponibile. Una corsia può contenere più segmenti se i loro testi stampati non si sovrappongono. La disponibilità include l'ingombro del messaggio: anche due sottolineature disgiunte occupano corsie diverse se altrimenti il testo dei messaggi colliderebbe. Le corsie non sono mantenute fra righe successive.

Ogni annotazione genera una finestra comprendente le proprie righe e il contesto richiesto, limitato ai confini del file. Finestre adiacenti o sovrapposte vengono unite. Fra finestre separate compare una riga con il margine vuoto seguito da ` | ...`. Le porzioni precedenti alla prima finestra e successive all'ultima non hanno un indicatore aggiuntivo.

File, codici e messaggi mantengono l'ASCII stampabile; tabulazioni e a capo sono rappresentati con `\t`, `\r`, `\n`, gli altri controlli con `\xHH`. Questa convenzione impedisce ai metadati di introdurre righe o sequenze ANSI. Il sorgente ASCII viene mostrato letteralmente dopo l'espansione delle tabulazioni e la separazione dei terminatori.

Configurazioni non valide, intervalli fuori limite e diagnostiche senza annotazioni sollevano `Invalid_argument`.
