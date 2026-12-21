# Source_map

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml.

Eseguire l'esempio e le verifiche incluse:

```sh
dune exec ./main.exe
```

Output:

```text
Testo generato: "# duedue"
Generato 3 -> origine.txt, offset 5, riga 2, colonna 2
origine.txt:5 -> [3; 6]
```

Il prefisso `# ` è letterale; l'intervallo `[4,7)` del documento viene copiato due volte. Gli offset sono byte, non caratteri Unicode. LF appartiene alla riga che termina; il byte successivo inizia la nuova riga. L'offset pari alla lunghezza non è interrogabile.

La costruzione valida prima tutti i documenti nell'ordine fornito, poi i frammenti nell'ordine fornito. Le copie vuote sono validate ma non creano segmenti. La ricerca generato-sorgente usa una ricerca binaria sui segmenti copiati; la ricerca inversa li visita in ordine generato, preservando tutte le occorrenze.
