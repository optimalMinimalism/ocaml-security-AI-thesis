# Liquidazione IVA

Richiede OCaml 5.x e Dune 3.x. Il codice usa soltanto la libreria standard OCaml; non sono necessarie librerie esterne. Dune è necessario per la compilazione.

Eseguire dalla directory del progetto:

```sh
dune exec ./main.exe
```

L'esempio produce, in centesimi:

```text
gennaio: vendite=5000 acquisti=0 credito_iniziale=0 debito_iniziale=0 saldo=5000 versamento=0 credito_riportato=0 debito_riportato=5000
febbraio: vendite=-1000 acquisti=1000 credito_iniziale=0 debito_iniziale=5000 saldo=3000 versamento=0 credito_riportato=0 debito_riportato=3000
marzo: vendite=0 acquisti=0 credito_iniziale=0 debito_iniziale=3000 saldo=3000 versamento=0 credito_riportato=0 debito_riportato=3000
```
