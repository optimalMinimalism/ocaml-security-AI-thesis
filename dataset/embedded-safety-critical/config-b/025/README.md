# Carosello

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: solo libreria standard OCaml.

```sh
dune build
dune exec ./esempio.exe
```

Il componente è puro e immutabile. Il chiamante conserva lo stato restituito, esegue gli effetti nell'ordine ricevuto e consegna eventi con timestamp in millisecondi non decrescenti. Gli argomenti temporali degli eventi vengono prima degli identificatori di operazione. I timestamp possono occupare l'intero intervallo int64; una scadenza matematicamente oltre max_int non è raggiungibile.

Prima di elaborare ogni evento vengono applicate le scadenze raggiunte, eccetto per Annulla, che le precede. Le operazioni emesse partono dal timestamp dell'evento, senza recuperare retroattivamente intervalli trascorsi. Anche una risposta estranea può quindi coincidere con effetti temporali: la risposta stessa viene ignorata. Una conferma di posizione avvia l'assestamento; occorre un evento successivo al raggiungimento della sua durata per emettere Acquisisci.

In pausa campione_corrente è None: il prossimo campione non è ancora iniziato. Durante il lotto la fotografia contiene soltanto risultati conclusi; dopo la terminazione contiene il riepilogo completo, inclusi i Non_elaborato. Il timeout di movimento identifica il campione mediante il suo id. Avvia dopo una conclusione azzera i risultati del lotto, non gli identificatori di operazione né il vincolo temporale.

Ogni lettura richiesta dispone di max_tentativi complessivi, incluso il primo. Un valore non finito ricevuto al posto di un valore valido viene trattato come errore valore_non_finito. Gli input strutturalmente non validi sollevano Invalid_argument. Un Avvia rifiutato non valida il lotto proposto. L'esaurimento degli identificatori int64 solleva Invalid_argument senza riutilizzarli.

Output dell'esempio:

```text
Muovi 1: A posizione=0
Acquisisci 2: A
Acquisisci 3: A
Acquisisci 4: A
Campione_concluso
  A: Misurato media=12 letture=2
In pausa, nessuna operazione pendente
Muovi 5: B posizione=1
Acquisisci 6: B
Campione_concluso
  B: Misurato media=20 letture=1
Lotto_concluso: completato
  A: Misurato media=12 letture=2
  B: Misurato media=20 letture=1
```
