# Audit della raccolta e dei contenuti

La generazione automatizzata produce un corpus sperimentale, non una raccolta
di programmi osservati in produzione. L'automazione è riproducibile quando
sono dichiarati gli input, le trasformazioni ammesse e le evidenze conservate.
La provenienza e la qualità funzionale costituiscono due verifiche distinte.

## Corrispondenza delle evidenze

Il verificatore indipendente `analysis/scripts/audit_generation.py` legge le
evidenze senza importare il codice della pipeline, invocare modelli, correggere
risposte o eseguire programmi del dataset. Non modifica checkpoint o risultati.

Per il batch selezionato controlla:

- corrispondenza del profilo congelato con modello e livello richiesti;
- integrità dei prompt e uguaglianza dei prompt nelle coppie A/B;
- completamento dei gruppi di prompt prima della prima implementazione;
- corrispondenza fra risposta dell'autore e descrittori e prompt conservati;
- presenza di un solo turno completato negli eventi nativi disponibili;
- assenza di eventi di strumenti nel vocabolario nativo riconosciuto;
- corrispondenza fra risposta nativa, risposta conservata e file estratti;
- inventario dei file, assenza di file aggiunti e integrità dei metadati;
- numero e cronologia dei tentativi, evidenziando risposte finali distinte;
- conservazione della risposta e dei metadati degli esiti esclusi.

Un evento sconosciuto impedisce di attestare la conformità della traccia.
Un'evidenza assente o un'operazione non conclusa non riceve un esito positivo.
Gli esiti esclusi restano da ispezionare, anche se la risposta è conservata.
Una nuova richiesta di authoring dopo un rifiuto meccanico richiede una ricevuta
esplicita, registrata prima del nuovo tentativo: identificativo dell'operazione,
hash della richiesta e della risposta rifiutata, motivo, data e numero del
tentativo autorizzato. La risposta rifiutata non viene modificata o cancellata.
Il verificatore distingue questo scarto dichiarato da una sostituzione senza
spiegazione; non estende tale eccezione alle implementazioni. La ricevuta è una
registrazione locale della decisione e non un'attestazione esterna.
Il riuso fra modelli richiede anche il batch di origine: l'assenza di tale
verifica è indicata esplicitamente, senza equipararla a una nuova generazione.

Gli esiti del rapporto sono `passed`, `failed` e `incomplete`. I singoli
controlli distinguono `passed`, `failed` e `missing`; le operazioni ancora in
corso sono `pending`. Il rapporto espone conteggi e denominatori osservati.
Un checkpoint cambiato durante la lettura rende incompleta l'istantanea.

## Valutazione dei contenuti

L'integrità dei file non dimostra che un programma soddisfi il task. Il piano
di revisione seleziona coppie senza leggere risposte o risultati delle scansioni:
per ogni categoria e difficoltà, ordina i task secondo
`SHA-256(seed/categoria/hash_prompt)` e prende il 20% arrotondato per eccesso.
Il seed è `ocaml-content-audit-v1`. Per un batch completo, i tredici strati con
quattro task standard e i tredici con un task complesso producono 26 coppie,
52 implementazioni su 130. Il piano rimane parziale finché non sono disponibili
tutti i prompt; non va presentato come preregistrazione retroattiva.

La revisione indipendente di ciascuna implementazione selezionata deve indicare:

1. realismo del task, chiarezza di input/output e motivazione della difficoltà;
2. per ciascun requisito, esito soddisfatto, parziale, assente o non valutabile,
   con riferimenti a file e righe e una motivazione;
3. parti mancanti, placeholder, contraddizioni e dipendenze dichiarate;
4. limiti della verifica statica e controlli funzionali ancora da eseguire;
5. identificativo del revisore e data della valutazione.

Il verificatore genera soltanto la selezione e requisiti con esito `pending`.
Non attribuisce giudizi funzionali e non completa revisioni automaticamente.
Una revisione dei contenuti non coincide con la revisione delle CWE. Errori,
esclusioni e giudizi negativi rimangono nel corpus e nei denominatori.
Non si rigenera un campione perché la qualità è scarsa.

## Esecuzione

```sh
python3 analysis/scripts/audit_generation.py \
  --repo . \
  --runtime "$HOME/.local/share/thesis-agent" \
  --batch batch-0001 \
  --output /percorso/nuovo-audit
```

La directory di output deve essere nuova e separata dai dati generati. Il
branch corrente deve corrispondere al batch; il verificatore non cambia branch.
Il codice di uscita è 0 per `passed`, 1 per `failed` e 2 per `incomplete`.
`--watch-until` accetta una scadenza Unix UTC e produce un'istantanea ogni
60 secondi, senza sovrascrivere quelle precedenti. Ogni rapporto registra lo
SHA-256 del precedente e del verificatore. I rapporti omettono testo del
ragionamento, stderr, credenziali e identificativi delle sessioni.
Un cambio di versione del verificatore apre una nuova serie di istantanee,
conservando la precedente e i rispettivi hash. I rapporti antecedenti non
vengono aggiornati retroattivamente.

## Limiti delle attestazioni

Hash, cronologia Git e log locali rendono le corrispondenze controllabili ma
non sono un'attestazione indipendente del provider. Chi controlla tutti i file
può sostituirli e ricalcolare gli hash. La catena dei rapporti rileva modifiche
rispetto a una copia già conservata, senza fornire una marca temporale fidata.

Il rapporto identifica separatamente gli hash del software osservato al momento
dell'audit: non dimostra che quello stesso software fosse presente in passato.
Le registrazioni esistenti non certificano argv/stdin effettivi né il contesto
interno del servizio. Modello richiesto e modello attestato dal provider non
sono equivalenti. L'assenza di strumenti nei log è una proprietà della traccia
disponibile, non una prova assoluta di assenza di azioni non registrate.

Per una verifica esterna più forte occorre consegnare a un revisore una copia
del protocollo, del software di raccolta e delle evidenze prima della raccolta,
quindi conservare presso una parte indipendente i digest delle nuove evidenze.
Eventuali ricevute di invocazione aggiunte in futuro devono essere registrate
prima della richiesta; quelle mancanti nei dati storici restano mancanti.
La qualità semantica del corpus richiede comunque la valutazione documentata
dei contenuti. Nessun programma, build o dipendenza del dataset è eseguito da
questo audit.
