Richiede OCaml 5.x, Dune 3.x e la libreria Unix distribuita con OCaml. Non sono necessarie altre librerie.

Eseguire l'esempio con `dune exec ./example.exe`. Il programma crea un file temporaneo, legge gli indici 1 e 3 e segnala il byte finale incompleto.

La dimensione del file viene rilevata all'apertura; il file deve rimanere invariato durante la chiamata. Gli accessi usano seek e lettura su un descrittore dedicato alla chiamata.
