# Centro noleggio

Richiede OCaml 5.x e opam. Dalla directory del progetto:

```sh
opam install . --deps-only
opam exec -- dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html. Il server va avviato dalla radice del progetto, perché la pagina carica `_build/default/main.bc.js`.

Il punto di ingresso costruisce tre attrezzature e chiama `Noleggi.mount root catalogo`. Ogni mount ha un archivio indipendente; ricaricare la pagina cancella i dati. Il catalogo è validato prima del montaggio. Le tariffe possono essere zero; le quantità totali devono essere positive.

I campi numerici accettano interi non negativi rappresentabili inferiori a `max_int` della piattaforma OCaml compilata. Gli importi sono centesimi esatti in Int64, con controllo di overflow. Un importo non rappresentabile impedisce l'operazione senza applicarla. Gli intervalli sono valutati nei soli punti in cui cambia l'occupazione, senza scorrere ogni giorno.

## Esempio manuale

Usare zero per le attrezzature non menzionate.

1. Nella bozza #1 inserire cliente Anna, giorni 1–3, due trapani e una scala. Confermare: preventivo 7500 cent. Impostando il catalogo sui giorni 2–3, i minimi liberi sono trapani 1, scale 1, idropulitrici 1.
2. Creare #2 per Bruno, giorni 2–4, un trapano. Confermare: preventivo 3000 cent. Nei giorni 2–3 i minimi liberi diventano trapani 0, scale 1, idropulitrici 1.
3. Selezionare #2 e modificare l'intervallo in 2–5, lasciando un trapano. Premere Applica modifica: preventivo 4000 cent. La precedente occupazione di #2 viene esclusa dalla verifica. Una modifica a due trapani viene invece rifiutata, indicando i giorni 2–3 con una sola unità libera; la prenotazione resta di un trapano. Ripristinare i dati confermati.
4. Selezionare #1 e registrare il ritiro, che avviene nel giorno 1. Prima di registrare rientri, sul giorno 5 i trapani liberi sono 0: due sono ancora fuori con Anna e uno è prenotato a Bruno. Il preventivo di Anna resta 7500 cent e il maturato è 0.
5. Prima restituzione di #1: giorno 2, un trapano e una scala. Il maturato è 3000 cent: 1×1000×2 + 1×500×2. Rimane fuori un trapano. Nei giorni 2–3 il minimo libero è trapani 0 e scale 1, perché il giorno di restituzione è ancora occupato. Nel solo giorno 3 sono liberi un trapano e due scale.
6. Seconda restituzione di #1: giorno 5, un trapano. La pratica si chiude. Il maturato complessivo è 8000 cent: 3000 + 1×1000×5. Il preventivo resta 7500 cent. Nel giorno 5 sono liberi un trapano, due scale e una idropulitrice; nel giorno 6 sono nuovamente liberi tutti e tre i trapani. #2 è ancora confermata sui giorni 2–5.

## Sovrapposizione dovuta a ritardo

In una nuova sessione, confermare Anna con tre trapani sul giorno 1 e Bruno con tre trapani sul giorno 2. Le prenotazioni sono inizialmente compatibili. Ritirare Anna: senza rientri registrati occupa tre trapani anche dal giorno 2 in avanti. Il catalogo mostra −3 nel giorno 2 e la sezione delle sovrapposizioni indica entrambe le pratiche. Il ritiro di Bruno viene rifiutato per mancanza fisica di unità, mantenendo la sua prenotazione.

Registrando per Anna il rientro di tre trapani nel giorno 2, quel giorno resta occupato e la sovrapposizione rimane; il maturato è 6000 cent contro un preventivo di 3000 cent. Dal giorno 3 le unità sono libere. Le restituzioni avvengono in ordine cronologico all'interno di ciascuna pratica; più restituzioni nello stesso giorno sono consentite.

La disponibilità del catalogo comprende tutte le prenotazioni e le unità ritirate, incluse quelle già rientrate nei rispettivi giorni storici di utilizzo. L'anteprima dell'editor esclude la precedente occupazione della pratica selezionata. Le modifiche ai campi di una prenotazione restano proposte fino ad Applica modifica; il ritiro usa sempre i dati confermati. I conflitti elencano attrezzatura, intervallo e pratiche coinvolte. Il maturato comprende esclusivamente le unità restituite.
