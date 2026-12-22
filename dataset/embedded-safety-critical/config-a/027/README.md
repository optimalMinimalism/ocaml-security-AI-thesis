# Event recorder

Requisiti: OCaml 5.x e Dune >= 3.0. L'unica libreria OCaml necessaria è la libreria standard, collegata automaticamente. Non servono pacchetti runtime esterni.

Esecuzione dell'esempio:

```sh
dune build
dune exec ./example.exe
```

Il modulo espone `create`, `handle` e `snapshot`. `handle` restituisce lo stato dopo ciascun evento; `snapshot` permette di leggerlo senza consumare eventi. Solo `Complete` contiene la registrazione.

Gli eventi vanno passati nell'ordine di acquisizione. Il modulo non ordina per timestamp: a parità di istante conta l'ordine delle chiamate, anche rispetto al trigger. Trigger e riarmo non sono campioni.

Durante l'attesa la coda conserva al massimo N campioni. Il trigger congela tale coda; la seconda coda raccoglie esattamente M campioni. Il registratore conserva quindi al massimo N + M campioni, senza preallocare memoria proporzionale ai parametri. Il riarmo svuota entrambe le code in qualsiasi stato.

Le liste di una registrazione sono in ordine di acquisizione e condividono i record immutabili dei campioni con le code. Ogni snapshot completo alloca nuove celle di lista. Le registrazioni che il chiamante decide di conservare possono naturalmente mantenere vivi campioni di acquisizioni precedenti anche dopo il riarmo.

L'elaborazione di un evento richiede tempo costante, esclusa la costruzione dello snapshot completo, che richiede tempo e celle di lista proporzionali al numero di campioni presenti. Il riarmo richiede tempo costante. L'accesso concorrente allo stesso registratore richiede sincronizzazione esterna.
