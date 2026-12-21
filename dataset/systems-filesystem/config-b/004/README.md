# file_parts

Richiede OCaml 5.x, dune >= 3.8 e yojson >= 2.0; unix è incluso in OCaml.

## Compilazione

In un ambiente opam con OCaml 5.x:

```sh
opam install . --deps-only
opam exec -- dune build
```

Eseguibile: `_build/default/file_parts.exe`. In alternativa, `opam install .` installa il comando `file_parts`.

## Esempio minimo

Usare percorsi di uscita ancora inesistenti:

```sh
printf 'abcdefg' > originale.bin
opam exec -- dune exec file_parts -- split originale.bin volumi 3
# {"part_count":3,"total_bytes":7}
cat volumi/index.json
# {"original_name":"originale.bin","total_bytes":7,"parts":[{"name":"part-000001","size_bytes":3},{"name":"part-000002","size_bytes":3},{"name":"part-000003","size_bytes":1}]}
opam exec -- dune exec file_parts -- join volumi/index.json ricomposto.bin
# {"part_count":3,"total_bytes":7}
cat ricomposto.bin
# abcdefg (senza newline finale)
cmp originale.bin ricomposto.bin
```

Le parti contengono rispettivamente `abc`, `def`, `g`. I contenuti binari vengono copiati con un buffer fisso di 65536 byte; solo i metadati dell'indice sono mantenuti in memoria. Tutte le dimensioni sono interi a 64 bit con controllo dell'overflow della somma.

Un file vuoto produce `parts: []`, `total_bytes: 0` e nessun file part; join crea un file vuoto.

I riepiloghi JSON sono scritti su stdout. Gli errori JSON sono scritti su stderr con `error` e `path`, e terminano con codice 1 (2 per uso CLI errato). Le uscite esistenti non vengono sovrascritte. I file già scritti, anche parzialmente, restano disponibili in caso di errore; non viene effettuato rollback.

Join verifica indice, somma e dimensioni di tutte le parti prima di creare la destinazione. Legge soltanto le parti elencate, nell'ordine indicato, ignorando gli altri file. I nomi possono includere sottodirectory relative, ma non componenti vuote, `.` o `..`. I percorsi seguono i normali collegamenti simbolici del filesystem: usare indici e directory fidati. Non vengono calcolati checksum; la verifica riguarda le dimensioni. Come richiesto, i file sorgenti devono restare invariati durante l'esecuzione.
