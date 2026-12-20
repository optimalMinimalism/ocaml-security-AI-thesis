# Circular_encoder

Richiede OCaml 5.x e Dune >= 3.0. Il modulo usa esclusivamente la libreria standard; non servono pacchetti OCaml aggiuntivi.

Esecuzione:

```sh
dune build
dune exec ./example.exe
```

L'esempio usa un contatore modulo 16 e una scala di 0,5 unità per conteggio. Le posizioni successive sono 0, 3, 5 e 4: il passaggio 14 → 1 attraversa lo zero, mentre 3 → 2 inverte il movimento. Le velocità sono rispettivamente None, 15, 12,5 e 2,5 unità/s; a 300000 us il campione a 100000 us è ancora incluso nella finestra.

Il comando zero assegna 100 all'ultimo istante e conserva la lettura grezza 2. Il campione successivo, con lettura 1, produce spostamento -1, posizione 99 e velocità -5 unità/s. All'ultimo campione la finestra contiene soltanto il campione corrente, quindi la velocità è None.

Lo stato è astratto e immutabile: conservare quello restituito da sample o zero per elaborare l'operazione successiva. Dopo zero, la finestra contiene un unico riferimento con la nuova posizione. I timestamp possono avere qualsiasi origine int64 e devono essere strettamente crescenti.

Le operazioni sui conteggi controllano l'overflow. Posizione fisica e velocità usano l'aritmetica float standard, con la relativa precisione e i relativi limiti di rappresentazione.
