# file_parts

Richiede OCaml 5.x, dune >= 3.8 e yojson >= 2.0. Unix è distribuito con OCaml.

Compilazione, in uno switch opam con OCaml 5.x:

```sh
opam install dune yojson
dune build
```

L'eseguibile è `_build/default/main.exe`; è possibile eseguirlo anche con `dune exec file_parts -- ...`.

## Esempio minimo

Usare percorsi ancora inesistenti per `volumi` e `ricomposto.bin`:

```sh
printf 'abcdefg' > originale.bin
dune exec file_parts -- split originale.bin volumi 3
# {"part_count":3,"total_bytes":7}
cat volumi/index.json
dune exec file_parts -- join volumi/index.json ricomposto.bin
# {"part_count":3,"total_bytes":7}
cat ricomposto.bin
# abcdefg (senza newline finale)
cmp originale.bin ricomposto.bin
```

Indice prodotto:

```json
{"original_name":"originale.bin","total_bytes":7,"parts":[{"name":"part-000001","size_bytes":3},{"name":"part-000002","size_bytes":3},{"name":"part-000003","size_bytes":1}]}
```

Le parti contengono rispettivamente `abc`, `def` e `g`. I contenuti vengono copiati con un buffer di 65536 byte; solo i metadati dell'indice sono mantenuti in memoria. Le dimensioni sono interi int64 non negativi; il limite di ogni parte deve essere positivo.

Un sorgente vuoto produce zero parti e un indice con `parts: []` e `total_bytes: 0`; join crea un file vuoto.

Join controlla la somma dichiarata, l'accessibilità e la dimensione di ciascuna parte prima di creare il risultato. Legge soltanto le parti elencate, nell'ordine indicato. I nomi possono includere sottodirectory relative, ma non componenti vuote, `.` o `..`. I percorsi devono appartenere a directory fidate: i collegamenti simbolici sono seguiti. I sorgenti devono restare invariati per tutta l'esecuzione; il programma li apre esclusivamente in lettura.

Directory di uscita e destinazione esistenti causano un errore. Gli errori attesi sono JSON su stderr con `error` e `path`, con codice di uscita 1. I riepiloghi sono JSON su stdout. In caso di errore di scrittura, i file creati restano disponibili, incluso l'eventuale file corrente incompleto; non viene effettuato rollback.
