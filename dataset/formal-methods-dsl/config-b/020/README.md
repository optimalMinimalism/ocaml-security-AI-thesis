# Configuratore booleano

Dipendenze: OCaml 5.x e Dune 3.8 o successivo; nessuna libreria esterna. Eseguire l'esempio con:

```sh
dune exec ./example/main.exe
```

L'API è esposta dai moduli `Syntax`, `Parser`, `Solver` e `Session`. `Session.create` valida il testo e crea la sessione; `Session.apply` restituisce risultati strutturati senza stampare. Gli identificatori numerici delle scelte sono distinti dai nomi dei vincoli mediante i costruttori `Choice` e `Constraint`. Anche un candidato respinto riceve un identificatore unico, che non viene riutilizzato da Undo.

L'esempio sceglie A=true: B=true e C=false sono forzate. La scelta C=true è respinta con un nucleo incompatibile; Remove elimina A e Undo la ripristina. Export produce quindi tutti e tre i valori con provenienza. Le preferenze influenzano solo la proposta. L'algoritmo enumera esattamente tutte le assegnazioni, quindi è destinato a modelli piccoli, con al massimo 16 feature.
