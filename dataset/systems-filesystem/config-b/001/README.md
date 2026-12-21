# disk_report

Richiede OCaml 5.x, Dune >= 3.0 e Yojson >= 2.0; `unix` è distribuita con OCaml.

## Compilazione

Da uno switch opam OCaml 5.x:

```sh
opam install . --deps-only
opam exec -- dune build
```

Esecuzione senza installazione:

```sh
opam exec -- dune exec disk_report -- RADICE K [NOME_ESCLUSO ...]
```

Facoltativamente, `opam install .` installa il comando `disk_report`.

## Esempio minimo

Usare un percorso `demo` non ancora esistente:

```sh
mkdir -p demo/sub demo/cache
printf abc > demo/a.txt
printf 12345 > demo/sub/b.bin
printf xx > demo/sub/c.bin
printf ignored > demo/cache/ignored.bin
ln -s sub demo/link
opam exec -- dune exec disk_report -- demo 2 cache
```

Struttura:

```text
demo/
  a.txt             (3 byte)
  sub/
    b.bin           (5 byte)
    c.bin           (2 byte)
  cache/
    ignored.bin     (7 byte, escluso)
  link -> sub       (ignorato)
```

JSON atteso, formattato per leggibilità:

```json
{
  "directories": [
    {"path": ".", "file_count": 3, "total_bytes": 10},
    {"path": "sub", "file_count": 2, "total_bytes": 7}
  ],
  "largest_files": [
    {"path": "sub/b.bin", "size_bytes": 5},
    {"path": "a.txt", "size_bytes": 3}
  ],
  "errors": []
}
```

I nomi esclusi corrispondono esattamente al basename delle directory discendenti, a qualsiasi profondità. La radice non viene esclusa. I percorsi JSON usano `/` e sono relativi alla radice. L'ordinamento dei percorsi è lessicografico OCaml, indipendente dalla locale.

La leggibilità dei file riguarda i metadati ottenibili tramite `lstat`: non vengono letti i contenuti. Le dimensioni sono logiche, non blocchi allocati. Ogni percorso regolare conta separatamente, inclusi gli hard link. I collegamenti simbolici, anche come radice, non vengono seguiti in un filesystem stabile.

Una directory che non si può aprire viene omessa dai risultati e segnalata in `errors`; le altre continuano a essere visitate. Se una lettura di directory fallisce dopo alcune voci, i risultati già acquisiti vengono conservati. Una radice inesistente o non apribile produce i tre array vuoti salvo l'errore in `errors`. Gli errori filesystem non cambiano lo stato di uscita, che resta 0; argomenti CLI invalidi producono stato 2. Con K=0 non vengono conservati candidati per la classifica.

Conteggi e somme usano `int64` e devono rientrare nel suo intervallo. La classifica conserva al massimo K candidati. La visita non è una fotografia atomica: modifiche concorrenti del filesystem possono cambiare risultati e permessi tra `lstat` e apertura. Usare una struttura stabile per risultati riproducibili; questa implementazione non costituisce un confine di sicurezza contro sostituzioni concorrenti dei percorsi.
