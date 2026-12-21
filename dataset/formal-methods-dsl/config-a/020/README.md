# Configuratore

Dipendenze: OCaml 5.x, Dune 3.x e sola libreria standard OCaml.

Eseguire l'esempio con `dune exec ./example.exe`.

L'esempio sceglie `a=true`, che forza `b=true` e `c=false`; tenta poi `c=true`, ottenendo un insieme incompatibile minimale; rimuove `a`, annulla la rimozione ed esporta la configurazione completa. Gli identificatori numerici delle scelte sono distinti dalle etichette dei vincoli e non vengono riutilizzati, anche per candidati respinti.

L'API pubblica è disponibile nei moduli `Configurator.Syntax`, `Configurator.Parser`, `Configurator.Solver` e `Configurator.Session`. Le parole chiave del DSL sono riservate. Le spiegazioni sono minimali per inclusione, non necessariamente di cardinalità minima.
