# Esempio Source_map

Requisiti: OCaml 5.x e Dune >= 3.0. L'unica libreria utilizzata è la libreria standard di OCaml; non servono dipendenze esterne.

Dalla directory del progetto:

```sh
dune exec ./main.exe
```

Output:

```text
Testo generato: ">ab\ncab\nc"
Generato 4 -> origine.txt, offset 3, riga 2, colonna 1
origine.txt, offset 3 -> [4; 8]
Generato 0 -> Unmapped
origine.txt, offset 4 -> []
```

Gli offset identificano byte esistenti: un offset uguale alla lunghezza è fuori dai limiti. I Copy usano intervalli con estremo finale escluso e ammettono intervalli vuoti. I documenti vengono validati nell'ordine ricevuto prima dei frammenti; i frammenti vengono poi validati nel loro ordine. Ogni fase si interrompe al primo errore.

La mappa memorizza i segmenti copiati e gli inizi delle righe, senza creare una voce per ogni byte generato. La ricerca diretta usa ricerche binarie; quella inversa scorre i segmenti conservando tutte le occorrenze in ordine crescente.
