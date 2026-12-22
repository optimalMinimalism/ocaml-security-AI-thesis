# Type_alias

Implementazione per OCaml 5.x. Nessuna libreria esterna: solo la libreria standard. Dune >= 3.0 serve per compilazione ed esecuzione.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune exec ./example.exe
dune runtest
```

L'esempio dichiara `PairList<a> = list(a * a)` e i due alias reciprocamente dipendenti `A = B`, `B = A`.

Output dell'esempio:

```text
Dichiarazione: dipendenza ciclica: A -> B -> A [catena: A -> B -> A]
Richiesta 1: list((int * int))
Richiesta 2: ERRORE dipendenza ciclica: A -> B -> A [catena: A -> B -> A]
Richiesta 3: list(('free * 'free))
```

## API

```ocaml
let diagnostics, results = Type_alias.normalize declarations requests
```

`results` conserva l'ordine delle richieste. Ogni successo contiene un tipo senza `Alias`. I parametri liberi delle richieste restano liberi, senza cattura durante la sostituzione.

La validazione visita tutte le dichiarazioni in ordine e tutti i corpi in preordine, da sinistra a destra. Riporta alias sconosciuti, arita' errate e parametri non dichiarati, continuando anche negli argomenti delle applicazioni errate. La lista delle diagnostiche delle dichiarazioni contiene questi errori locali e un percorso chiuso rappresentativo per ogni componente fortemente connessa ciclica. La diagnostica di una componente segue gli errori locali della sua prima dichiarazione nell'input. Non vengono duplicate diagnostiche sulle dichiarazioni che dipendono indirettamente da un errore.

Tutti i riferimenti sintattici ad alias noti formano archi, anche negli argomenti inutilizzati e nelle applicazioni con arita' errata. Tarjan individua le componenti cicliche, inclusi gli auto-riferimenti. Il percorso rappresentativo parte dal primo membro della componente nell'input e segue deterministicamente l'ordine degli archi nei corpi; non deve necessariamente attraversare tutti i membri.

Per una richiesta si controllano nome e arita', poi l'eventuale invalidita' locale o ciclica dell'alias, poi gli argomenti da sinistra a destra, infine il corpo. Gli argomenti vengono normalizzati anche se il parametro non e' usato. Il primo errore interrompe soltanto quella richiesta. Un errore locale ha precedenza su un ciclo quando entrambi rendono invalida la stessa dichiarazione; entrambe le diagnostiche restano nella lista delle dichiarazioni.

`diagnostic.chain` conserva il contesto attraverso alias e argomenti. Per un ingresso in una componente ciclica, include un percorso interno fino all'inizio del ciclo rappresentativo, seguito dal ciclo chiuso. `Cyclic_dependency` contiene sempre il solo ciclo rappresentativo.

I nomi delle dichiarazioni devono essere univoci e i parametri di ogni dichiarazione distinti, come previsto dal contratto d'ingresso. L'espansione produce alberi espliciti: alias che duplicano i parametri possono naturalmente generare output molto grandi.
