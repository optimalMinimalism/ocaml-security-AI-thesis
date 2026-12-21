# Avventura TCP

Requisiti: OCaml 5.x, MirageOS 4.x, dune, ocamlfind, Lwt, Cstruct, mirage-stack e mirage-flow. In uno switch opam con OCaml 5.x:

```sh
opam install mirage dune ocamlfind lwt cstruct mirage-stack mirage-flow mirage-unix
mirage configure -t unix
make depend
make
```

Avviare il binario generato, per esempio `./dist/avventura --port 2323` (il percorso esatto è indicato dall'output della compilazione). Connettersi con `nc 127.0.0.1 2323`. Il backend Unix può richiedere la configurazione di rete indicata dalla documentazione Mirage per l'ambiente scelto.

Esempio di sessione, dove le righe precedute da `>` sono inviate dal client:

```text
Sei nell'atrio.
Uscite: NORD, EST
Oggetti: chiave
> PRENDI chiave
Hai preso: chiave.
> VAI nord
Ti sei spostato.
Sei in biblioteca.
Uscite: SUD
Oggetti: libro
> INVENTARIO
Inventario: chiave
> ESCI
Arrivederci.
```

I comandi sono confrontati senza distinzione fra lettere ASCII maiuscole e minuscole. I nomi degli oggetti configurati sono conservati nelle risposte. Ogni connessione riceve una copia indipendente dello stato degli oggetti.
