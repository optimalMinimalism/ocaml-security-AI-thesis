# Catalogo MirageOS

Il servizio usa un KV read-only incorporato con `crunch` e uno stack di rete Mirage. Le chiavi sono relative a `data/`. I segmenti di lingua e identificativo accettano lettere ASCII, cifre, trattino e underscore, con una lunghezza massima di 128 caratteri. Un parametro `lang` ripetuto, vuoto o non valido produce 400. La risposta di `/languages` è un array JSON di nomi di directory di primo livello.

## Dipendenze e build Unix

Usare OCaml 5.x e installare MirageOS, Dune, Lwt, mirage-kv, cohttp-mirage, uri e yojson con opam:

```sh
opam install mirage dune lwt mirage-kv cohttp-mirage uri yojson
mirage configure -t unix
make depend
make
```

`mirage configure` e `make` generano i file specifici del target, incluso il codice di avvio Mirage e le relative regole Dune; non modificarli a mano. Il contenuto di `data/` viene incorporato al momento della build: dopo modifiche ai messaggi occorre ricompilare.

## Esecuzione ed esempi

Avviare il binario Unix generato nella directory corrente, impostando eventualmente le variabili d'ambiente prima dell'avvio:

```sh
PORT=8080 DEFAULT_LANGUAGE=en ./dist/catalog
```

Il percorso esatto del binario generato può dipendere dalla versione degli strumenti Mirage; il comando `make` ne indica la posizione. Per lo stack Unix configurare l'interfaccia di rete come richiesto dal backend Mirage utilizzato.

```sh
curl -i 'http://localhost:8080/messages/welcome?lang=it'
# 200, Content-Language: it, Benvenuto!

curl -i 'http://localhost:8080/messages/welcome?lang=fr'
# 200, Content-Language: en, Welcome! (ripiego)

curl -i 'http://localhost:8080/messages/welcome'
# 200, Content-Language: en, Welcome!

curl -i 'http://localhost:8080/languages'
# 200, ["en","it"]

curl -i 'http://localhost:8080/messages/unknown'
# 404
```
