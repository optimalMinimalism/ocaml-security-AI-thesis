# Dosatore

Requisiti: OCaml 5.x e Dune 3.x. Librerie necessarie: soltanto la libreria standard OCaml; nessuna dipendenza esterna a runtime.

Eseguire l'esempio con:

```sh
dune exec ./esempio.exe
```

Il controllore restituisce effetti ordinati senza azionare direttamente la valvola. Il chiamante deve applicarli alle periferiche. Il volume nella fotografia è approssimato in virgola mobile; il conteggio degli impulsi resta esatto entro il limite di `int64`.
