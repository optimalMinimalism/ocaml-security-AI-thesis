# export_queue

Richiede OCaml 5.x, dune 3.x, yojson e la libreria unix distribuita con OCaml. Per esempio, con opam:

```sh
opam install dune yojson
dune build
```

La sintassi è `dune exec ./export_queue.exe -- COMANDO RADICE [ARGOMENTO]`. `add` riceve il JSON come singolo argomento. I nomi delle copie partono da `000000`. Le dimensioni nel manifesto e nello stato sono numeri JSON a 64 bit; nei metadati interni sono stringhe decimali.

Esempio completo, usando percorsi assoluti creati nella directory corrente:

```sh
mkdir -p example-input
printf 'primo\n' > example-input/a.txt
printf 'secondo\n' > example-input/b.txt
ROOT="$PWD/example-queue"
A="$PWD/example-input/a.txt"
B="$PWD/example-input/b.txt"
dune exec ./export_queue.exe -- init "$ROOT"
dune exec ./export_queue.exe -- add "$ROOT" "{\"id\":\"first\",\"sources\":[\"$A\"],\"dependencies\":[]}"
dune exec ./export_queue.exe -- add "$ROOT" "{\"id\":\"second\",\"sources\":[\"$B\"],\"dependencies\":[\"first\"]}"
dune exec ./export_queue.exe -- pause "$ROOT" first
dune exec ./export_queue.exe -- status "$ROOT"
dune exec ./export_queue.exe -- resume "$ROOT" first
dune exec ./export_queue.exe -- step "$ROOT"
dune exec ./export_queue.exe -- step "$ROOT"
dune exec ./export_queue.exe -- status "$ROOT"
cat "$ROOT/exports/first/manifest.json"
cat "$ROOT/exports/second/manifest.json"
```

Ogni invocazione produce una risposta JSON; gli errori restituiscono anche un codice di uscita diverso da zero. Le invocazioni non devono essere concorrenti. La pubblicazione usa file temporanei e rinomina atomica sullo stesso filesystem; la persistenza dopo un'interruzione improvvisa dell'alimentazione dipende anche dalle garanzie del filesystem.
