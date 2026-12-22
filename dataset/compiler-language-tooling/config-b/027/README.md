# Diagnostic_renderer

## Dipendenze ed esecuzione

OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa soltanto la libreria standard.

```sh
dune build
dune exec ./demo.exe
```

Il modulo pubblico è `Diagnostic_renderer`; tipi e firme sono in `diagnostic_renderer.mli`.

## Formato esatto

Ogni diagnostica conserva l'ordine di input e produce:

```text
error[CODICE]: messaggio
 --> nomefile:riga:colonna
N | sorgente espanso
  | sottolineature e messaggi
```

La severità è `error` oppure `warning`. La posizione nell'intestazione è quella iniziale della prima annotazione, non necessariamente la prima nel sorgente. Ogni riga termina con LF; tra diagnostiche è presente una riga vuota. Nessuna diagnostica produce la stringa vuota.

La larghezza del campo numerico è il numero di cifre del massimo numero di riga mostrato nella diagnostica. I numeri sono allineati a destra. Le righe di sottolineatura usano altrettanti spazi prima di ` | `. Non vengono aggiunti spazi finali, salvo quelli già presenti nel sorgente. Tra finestre separate compare una riga con lo stesso prefisso e `...`; non vengono indicati i margini omessi prima della prima finestra o dopo l'ultima.

Ogni annotazione seleziona le proprie righe interessate, estese del contesto configurato e limitate al sorgente. Le finestre sono ordinate per riga e unite se sovrapposte o adiacenti. Tutte le righe delle finestre vengono mostrate, anche se prive di sottolineature.

Per ciascuna riga, le annotazioni sono elaborate nell'ordine originale. Ogni segmento viene assegnato alla prima corsia libera: due segmenti possono condividere una corsia soltanto se non si sovrappongono né le sottolineature né i rispettivi messaggi. Ogni corsia occupa una riga di output. La numerazione delle corsie riparte per ogni riga sorgente. I segmenti della stessa corsia vengono stampati da sinistra a destra. Un messaggio non vuoto segue immediatamente la propria sottolineatura, separato da un solo spazio; un messaggio vuoto non aggiunge spazi.

Le colonne visuali sono numerate da uno. I tab avanzano fino al successivo multiplo di `tab_width` misurato dalla colonna zero. Per esempio, con ampiezza quattro un tab iniziale occupa quattro celle e il carattere successivo inizia alla colonna cinque.

LF e CRLF sono terminatori senza celle visuali. Un offset sul LF, o sul CR/LF di CRLF, indica la posizione immediatamente successiva all'ultima cella della riga precedente. Un offset dopo il terminatore indica l'inizio della riga seguente. Un terminatore finale crea una riga vuota finale; il sorgente vuoto contiene una riga vuota. L'offset EOF è valido.

Gli estremi finali delle posizioni consultabili restano esclusivi. Se un intervallo termina all'inizio di una riga successiva, quella riga non viene sottolineata. Negli intervalli multilinea si sottolineano le celle dalla posizione iniziale alla fine della prima riga, tutte le celle delle righe intermedie e le celle prima dell'estremo finale sull'ultima riga interessata. Il messaggio appare soltanto sull'ultima riga interessata. Un segmento senza celle, compresi gli intervalli vuoti e le righe vuote attraversate, produce un solo `^` alla posizione pertinente. Anche un intervallo che seleziona soltanto un terminatore produce dunque un accento circonflesso.

Per impedire l'iniezione di controlli nel terminale, i controlli ASCII non strutturali del sorgente, compreso un CR isolato, vengono mostrati come `\xHH` e occupano quattro colonne visuali. I tab sono invece espansi e i terminatori riconosciuti vengono rimossi. Nei metadati e nei messaggi LF, CR e tab diventano rispettivamente `\n`, `\r` e `\t`; gli altri controlli diventano `\xHH`. Per messaggi non ASCII il renderer non tenta di stimare la larghezza Unicode: usare metadati ASCII quando serve l'allineamento esatto delle corsie.

Configurazioni non valide, sorgenti non ASCII, intervalli fuori dai limiti e diagnostiche senza annotazioni sollevano `Invalid_argument`.

## Esempio incluso

`demo.ml` usa un sorgente con tab iniziali, due annotazioni sovrapposte e una terza annotazione multilinea. L'output esatto è:

```text
error[E001]: esempio
 --> demo.ml:1:9
1 |     let x = 1
  |         ^ A
  |         ^^^^^ B
  |             ^
2 |     let y = x + 2
  | ^^^^^^^^^^^^^^^^^ M
```

Le posizioni della terza annotazione sono `(1, 13)` e `(2, 18)`. L'eseguibile verifica anche queste posizioni con `assert`.
