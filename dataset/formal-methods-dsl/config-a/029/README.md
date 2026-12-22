# Resolver modulare

Richiede OCaml 5.x e Dune >= 3.0. Usa soltanto la libreria standard OCaml; non richiede librerie esterne.

Dalla directory del progetto:

```sh
dune exec ./example/main.exe
```

La libreria espone `Resolver.resolve : Ast.module_ list -> report`. Il rapporto contiene sempre grafo e componenti fortemente connesse; `linked` contiene l'AST completo soltanto quando `diagnostics` è vuoto. Ogni riferimento collegato contiene il simbolo della dichiarazione destinataria. Gli identificatori dei nodi originali sono conservati.

Nel primo esempio i simboli sono:

```text
A.x symbol=0: 10
B.x symbol=1: 20
B.result symbol=2: Let(x, symbol=3, Ref(node=10, symbol=1), Pair(Ref(node=12, symbol=3), Ref(node=13, symbol=0)))
```

L'inizializzatore del Let vede `B.x`; il corpo vede il nuovo simbolo locale. `a.x` raggiunge l'esportazione di A. Il grafo contiene `B -> A`, con due componenti non cicliche.

Il secondo esempio apre A e D, che esportano entrambi x. Produce:

```text
AST collegato assente
Errore in C, nodo 37: x ambiguo: A#0, D#1
```

Aprire due volte `a`, oppure aprire due alias dello stesso modulo, non duplica il candidato: l'ambiguità riguarda dichiarazioni distinte.

Le dichiarazioni globali vengono registrate prima della risoluzione delle espressioni. Ogni Let introduce un nuovo ambito contenente un solo nome, quindi può oscurare un globale o un Let esterno senza essere una dichiarazione duplicata. I duplicati globali e gli alias duplicati vengono diagnosticati mantenendo la prima associazione per proseguire la raccolta degli errori.

Le importazioni mancanti sono diagnosticate sull'importazione. Gli usi di un alias dichiarato verso un modulo mancante non ripetono lo stesso errore. Tutti i rami delle espressioni vengono visitati anche dopo un errore.

Il grafo conserva tutte le importazioni dichiarate, incluse quelle duplicate o verso moduli assenti. Le componenti considerano soltanto i moduli presenti nell'input. Ogni gruppo elenca i membri in ordine di input, indica se è ciclico e riporta esplicitamente i moduli con autoanelli. I cicli non sono errori.

Gli ID dei simboli partono da zero: prima tutte le dichiarazioni globali nell'ordine dell'input, poi i Let visitati per modulo, dichiarazione ed espressione, da sinistra a destra. Non viene usato stato globale tra chiamate a resolve.
