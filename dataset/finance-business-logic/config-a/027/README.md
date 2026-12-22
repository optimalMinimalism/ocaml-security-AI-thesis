# Rimborsi

Requisiti: OCaml 5.x e Dune >= 3.0. Il modulo usa soltanto la libreria standard OCaml; non servono librerie esterne. Dune è lo strumento di compilazione.

Dalla directory contenente i file:

```sh
dune build
dune exec ./main.exe
```

Output previsto:

```text
Ada 2026-12: km=220 franchigia=100 teorico=2900 riconosciuto=2000 cent
  T001 2026-12-02: km=120 franchigia=100 primo=20 secondo=0 teorico=600 riconosciuto=600 escluso=0 cent
  T002 2026-12-10: km=100 franchigia=0 primo=30 secondo=70 teorico=2300 riconosciuto=1400 escluso=900 cent
```

T001 attraversa la franchigia mensile e usa 20 km del primo scaglione. T002 esaurisce i 30 km restanti del primo scaglione e percorre altri 70 km nel secondo. Dei suoi 2300 centesimi teorici, soltanto 1400 sono riconosciuti perché il massimale residuo è 1400.

Le distanze e gli importi pubblici sono `int64`; nessun calcolo usa virgola mobile. Le date sono validate prima dell'ordinamento. Gli identificativi devono essere univoci nell'intero input. I totali e i prodotti sono controllati per evitare overflow silenziosi. Politiche non valide, date errate e chilometri negativi generano `Invalid_argument`; un risultato non rappresentabile genera `Rimborsi.Overflow`.
