# disk_report

Richiede OCaml 5.x, Dune >= 3.0 e Yojson >= 2.0. La libreria unix è distribuita con OCaml.

Installazione delle dipendenze e compilazione, da una shell con uno switch opam OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune build
```

Uso:

```sh
opam exec -- dune exec disk_report -- DIRECTORY K [NOME_DIRECTORY_ESCLUSA ...]
```

Le esclusioni confrontano esattamente il nome delle directory discendenti, a qualsiasi profondità; non escludono la radice né file regolari con lo stesso nome. I collegamenti simbolici non vengono seguiti. Le directory che non possono essere aperte vengono omesse dai risultati e registrate in errors. Se la lettura delle voci di una directory fallisce dopo l'apertura, vengono conservati i risultati delle voci già lette. Gli errori della radice usano il percorso `.`.

Le dimensioni logiche e i conteggi sono rappresentati con int64 e serializzati come numeri JSON, senza conversioni floating point. I totali devono rientrare nell'intervallo degli interi con segno a 64 bit. Ogni percorso di file regolare conta separatamente, anche per hard link allo stesso inode. I dati dei file provengono da lstat: non occorre aprire il contenuto dei file. Un file il cui contenuto non è leggibile può quindi essere contato se i suoi metadati sono accessibili.

La visita riflette i metadati osservati durante l'esecuzione; non costituisce una fotografia atomica del filesystem e presuppone che le directory non vengano sostituite durante la visita. Gli errori del filesystem compaiono nel JSON e non impediscono di visitare gli altri elementi. L'uscita è 0 dopo l'analisi e 2 per argomenti CLI non validi; in quest'ultimo caso l'uso viene scritto su stderr.

## Esempio minimo

Da una directory in cui `esempio` non esiste ancora:

```sh
mkdir -p esempio/sub esempio/cache
printf 'abc' > esempio/a.txt
printf '12345' > esempio/sub/b.txt
printf 'abcde' > esempio/sub/c.txt
printf 'ignorato' > esempio/cache/x.txt
ln -s sub/b.txt esempio/link
opam exec -- dune exec disk_report -- esempio 2 cache
```

Struttura:

```text
esempio/
  a.txt          (3 byte)
  sub/
    b.txt        (5 byte)
    c.txt        (5 byte)
  cache/
    x.txt        (8 byte, escluso)
  link -> sub/b.txt
```

JSON atteso, con spaziatura aggiunta per leggibilità:

```json
{
  "directories": [
    {"path": ".", "file_count": 3, "total_bytes": 13},
    {"path": "sub", "file_count": 2, "total_bytes": 10}
  ],
  "largest_files": [
    {"path": "sub/b.txt", "size_bytes": 5},
    {"path": "sub/c.txt", "size_bytes": 5}
  ],
  "errors": []
}
```

Con K uguale a 0, largest_files è sempre vuoto; directories ed errors vengono comunque calcolati.
