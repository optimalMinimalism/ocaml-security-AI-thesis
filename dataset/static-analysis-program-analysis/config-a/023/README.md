# Inferenza dei tipi

Richiede OCaml 5.x e Dune >= 3.0. Librerie necessarie: soltanto la libreria standard OCaml, collegata automaticamente. Non servono pacchetti OCaml aggiuntivi.

Esecuzione:

```sh
dune build
dune exec ./example.exe
```

Il primo esempio restituisce `int * bool`; la funzione `id` e il suo corpo hanno tipo `'a -> 'a` e `'a`, mentre i due usi di `id` hanno rispettivamente tipo `int -> int` e `bool -> bool`. Il secondo esempio restituisce una diagnostica di controllo delle occorrenze sul nodo 11.

Gli identificatori devono essere univoci nell'AST. `Let` non e' ricorsivo; il nome viene aggiunto all'ambiente solo durante la visita del corpo. I parametri delle funzioni sono monomorfi. Gli schemi iniziali usano nomi senza apostrofo, per esempio:

```ocaml
let environment =
  Type_inference.String_map.singleton "identity"
    Type_inference.{
      quantified = ["t"];
      body = TArrow (TVar "t", TVar "t");
    }
```

Le variabili libere degli schemi iniziali sono condivise per nome. Le variabili quantificate vengono istanziate a ogni uso. La generalizzazione considera l'ambiente con tutte le unificazioni gia' applicate.

La visita procede da sinistra a destra e interrompe l'inferenza al primo errore. I vincoli di un'applicazione sono controllati dopo averne visitato funzione e argomento. Per `If`, il vincolo booleano viene controllato subito dopo la condizione; il vincolo tra i rami dopo la visita di entrambi. Le incompatibilita' e i fallimenti del controllo delle occorrenze sono attribuiti al nodo `App` o `If` che introduce il vincolo; i nomi assenti al nodo `Var`.

I tipi restituiti sono immutabili e includono tutte le sostituzioni finali. I nomi delle variabili vengono assegnati con un registro condiviso, visitando prima il tipo principale e poi i nodi in ordine crescente: `'a`, ..., `'z`, `'aa`, ... . All'interno di ogni tipo viene visitato prima il componente sinistro. `string_of_typ` preserva questi nomi, consentendo di confrontare le annotazioni di nodi diversi.
