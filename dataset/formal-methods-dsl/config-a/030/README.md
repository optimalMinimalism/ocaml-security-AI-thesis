# Configuratore booleano

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: solamente la libreria standard OCaml. Dune è lo strumento di compilazione.

Eseguire dalla directory del progetto:

```sh
dune exec ./example/main.exe
```

L'API è esposta dai moduli `Configurator.Syntax`, `Parser`, `Solver` e `Session`. `Session.create` analizza e valida il testo, quindi verifica la compatibilità iniziale. Gli errori sono valori strutturati. `Session.apply` restituisce una nuova sessione persistente e una risposta; usare sempre la sessione restituita anche dopo un rifiuto, per mantenere progressivi gli identificatori dei tentativi. Un rifiuto conserva scelte, vista e storia; avanza soltanto il contatore degli identificatori. Il tipo somma `Solver.evidence` distingue strutturalmente le etichette dei vincoli dagli identificatori delle scelte.

Esempio di uso senza stampa:

```ocaml
open Configurator
let text = "feature A; feature B; feature C; constraint implies: A -> B; constraint excludes: !(B && C); default A = true;"
let result =
  match Session.create text with
  | Error error -> Error error
  | Ok initial ->
      let next, response = Session.apply initial (Session.Choose ("A", true)) in
      Ok (next, response, Session.inspect next)
```

Il programma dimostrativo esegue:

1. `Inspect`: tutte le caratteristiche sono libere; la proposta è A=true, B=true, C=false grazie alla preferenza.
2. `Choose(A,true)`: accetta choice:1; B=true è forzato da `implies` e choice:1, C=false da entrambi i vincoli e choice:1.
3. `Choose(C,true)`: respinge choice:2. Il nucleo è composto da `implies`, `excludes`, choice:1 e choice:2. Rimuovendo un qualsiasi elemento il nucleo diventa compatibile.
4. `Remove(A)`: tutte le caratteristiche tornano libere.
5. `Undo`: ripristina choice:1 e le conseguenze forzate.
6. `Export`: restituisce A=true con provenienza Explicit choice:1, B=true e C=false con provenienza Derived e le rispettive spiegazioni.

Le preferenze non cambiano la classificazione e non consentono di esportare caratteristiche libere. `Incomplete` riporta i loro nomi nell'ordine delle dichiarazioni.

Il lexer riserva `feature`, `constraint`, `default`, `true`, `false`. Riga e colonna iniziano da uno; le colonne contano caratteri del testo ASCII del DSL e una tabulazione conta una colonna. Gli errori sintattici fermano il parsing al primo errore; dopo un parsing riuscito la validazione raccoglie duplicati e riferimenti sconosciuti. Sono accettate dichiarazioni in qualunque ordine, inclusi riferimenti a caratteristiche dichiarate successivamente.

Il solver enumera tutte le assegnazioni in ordine lessicografico secondo le dichiarazioni, con false prima di true. Memorizza l'universo completo e filtra ogni sottoinsieme di evidenze su quell'universo, anche durante la minimizzazione. Un passaggio di eliminazione produce nuclei e spiegazioni minimali per inclusione, non necessariamente di cardinalità minima. La proposta massimizza il numero di preferenze soddisfatte e conserva la prima assegnazione in caso di pareggio. Il costo è esponenziale nel numero di caratteristiche; il limite validato è 16. Le spiegazioni possono richiedere numerose scansioni dell'universo, perciò l'implementazione è destinata a piccoli modelli.
