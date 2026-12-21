# Carosello

Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne, soltanto la libreria standard OCaml.

Esecuzione: `dune exec ./esempio.exe`.

L'esempio esegue un ritentativo dopo un errore, richiede la pausa durante il primo campione e riprende prima del secondo. L'output è:

```text
Muovi 1: A posizione 0
Acquisisci 2: A
Acquisisci 3: A
Campione A: misurato media=4 letture=1
Muovi 4: B posizione 1
Acquisisci 5: B
Campione B: misurato media=6 letture=1
Lotto completato
  A: misurato media=4 letture=1
  B: misurato media=6 letture=1
```

I timestamp possono occupare l'intero intervallo int64 e devono essere non decrescenti tra tutte le chiamate, anche tra lotti. Una scadenza matematica oltre il massimo int64 non è raggiungibile. Le configurazioni, i lotti e le letture non validi causano `Invalid_argument`; anche l'esaurimento degli identificatori causa tale eccezione. Lo stato è immutabile: conservare quello restituito da ogni chiamata. Gli identificatori sono progressivi lungo questa sequenza di stati; non utilizzare rami concorrenti dello stesso stato per comandare lo stesso hardware.
