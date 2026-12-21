# Sessione editor

Dipendenze: OCaml 5.x, Dune 3.x e la libreria Unix distribuita con OCaml.

Compilare con `dune build` ed eseguire, ad esempio, `dune exec ./demo.exe -- vi`. Il primo argomento è l'eseguibile dell'editor; eventuali argomenti successivi sono passati all'editor prima del percorso temporaneo. Senza argomenti viene usato `vi`. L'editor eredita stdin, stdout e stderr del processo chiamante.
