# Resolver modulare

Implementazione OCaml 5.x che opera direttamente sull'AST. Nessun parser e nessuna valutazione delle espressioni.

## Dipendenze ed esecuzione

- OCaml 5.x.
- Dune >= 3.0 come strumento di compilazione.
- Soltanto la libreria standard OCaml; nessuna libreria esterna.

Dalla radice del progetto:

```sh
dune build
dune exec ./example/main.exe
dune runtest
```

## API

`Resolver.resolve : Ast.modul list -> report` restituisce sempre diagnostiche, grafo delle importazioni dichiarate e componenti fortemente connesse. `linked` contiene l'AST collegato soltanto in assenza di errori. Non vengono restituiti AST parzialmente collegati.

Ogni modulo, importazione, apertura, dichiarazione ed espressione possiede un `id` fornito dal chiamante, distinto nell'intero input. Il nodo `Let` identifica anche la sua dichiarazione locale. Un riferimento collegato conserva il nome originale e contiene l'identificatore del simbolo destinatario, non un nuovo simbolo per ciascun uso.

Gli identificatori di simbolo partono da zero a ogni chiamata. Sono assegnati prima a tutte le dichiarazioni globali nell'ordine dell'input; successivamente ai `Let`, visitando moduli e dichiarazioni nello stesso ordine, coppie da sinistra a destra e inizializzatore prima del nuovo legame. Le tabelle hash non vengono enumerate per determinare l'ordine degli output.

Ogni `Let` introduce un ambito nuovo esclusivamente per il corpo: il suo inizializzatore usa l'ambiente esterno. I nomi globali duplicati sono errori; due `Let` annidati con lo stesso nome sono invece oscuramenti leciti. Gli alias di importazione costituiscono uno spazio dei nomi separato.

La ricerca semplice usa nell'ordine: ambiente lessicale, globali del modulo, esportazioni aperte. Le aperture sono esplicite: importare non equivale ad aprire. I candidati aperti vengono deduplicati per simbolo, anche quando due alias diversi importano lo stesso modulo. La ricerca qualificata usa soltanto gli alias di importazione e verifica l'esportazione, anche per un'autoimportazione.

Le diagnostiche includono il modulo e il nodo responsabile. La raccolta continua dopo gli errori. Un modulo importato inesistente è diagnosticato sull'importazione, senza ripetere lo stesso errore su ogni riferimento che ne dipende. In presenza di duplicati si usa la prima dichiarazione per proseguire la raccolta, ma il rapporto non contiene un AST collegato.

Il grafo conserva un arco per ogni importazione dichiarata, anche duplicata o diretta a un modulo mancante. Le componenti considerano soltanto moduli presenti nell'input. Includono anche i singoletti aciclici; `cyclic` distingue i gruppi ciclici, mentre `self_loop` segnala la presenza di almeno un autoanello nella componente. Membri e componenti seguono l'ordine iniziale dei moduli, non un ordinamento topologico. I cicli non sono errori.

## Esempio

`example/main.ml` costruisce due moduli: `A` esporta `x`; `B` importa `A` come `Lib`, dichiara un proprio `x` e introduce un ulteriore `x` locale mediante `Let`.

Output:

```text
=== Due moduli: importazione e oscuramento ===
import B --Lib--> A
SCC [A] cyclic=false self_loop=false
SCC [B] cyclic=false self_loop=false
decl A.x -> #0
decl B.x -> #1
decl B.result -> #2
  ref @11 Lib.x -> #0
  ref @13 x -> #1
  let @14 x -> #3
  ref @16 x -> #3
=== Ambiguita tra esportazioni aperte ===
import C --Left--> A
import C --Right--> B
SCC [A] cyclic=false self_loop=false
SCC [B] cyclic=false self_loop=false
SCC [C] cyclic=false self_loop=false
errore C @113: nome ambiguo x: A.x#0, B.x#1
AST collegato: assente
```

Il secondo scenario usa tre moduli: due esportatori distinti e un consumatore che li apre entrambi. Serve un terzo modulo per mostrare l'ambiguità senza che un globale del consumatore abbia precedenza sui nomi aperti.
