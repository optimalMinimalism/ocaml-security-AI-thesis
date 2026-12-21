# Guida museale OCaml

Richiede OCaml 5.x, opam e Python 3 per il server locale dell'esempio. Non utilizza servizi remoti né framework JavaScript.

## Compilazione e avvio

Dalla directory del progetto, con uno switch OCaml 5.x attivo:

```sh
opam install . --deps-only
opam exec -- dune build main.bc.js
python3 -m http.server 8000
```

Aprire http://localhost:8000/index.html. Il file HTML carica `_build/default/main.bc.js`; per distribuire l'applicazione è sufficiente pubblicare l'HTML e il JavaScript mantenendo quel percorso, oppure aggiornare `src` dopo aver copiato il JavaScript.

## Esempio d'uso

Il componente viene montato da `main.ml` tramite `Museum_visit.mount root config`. Tutti gli orari sono minuti interi dalla mezzanotte, tra 0 e 1440. L'interfaccia visualizza anche gli orari nel formato HH:MM. Le durate e i trasferimenti sono minuti; la matrice contiene ogni coppia ordinata, ingresso incluso.

L'itinerario iniziale contiene tutte e tre le sale e le due sessioni. Entrando alle 09:00, si arriva nella Sala antica alle 09:05 e si attendono cinque minuti prima dell'apertura. La visita termina alle 09:40; la sessione nella stessa sala inizia alle 10:00, producendo altri venti minuti di attesa.

Prima dell'avvio, provare i pulsanti Su e Giù per osservare il ricalcolo completo. Spostando la Galleria prima della sessione delle 10:00 si rende quella sessione incompatibile: rimane visibile e l'avvio è disabilitato. Ripristinare l'ordine per iniziare.

Durante la visita, completare la prima sala indicando 610 (10:10). La sessione successiva risulterà in ritardo, ma i comandi Completa e Salta resteranno disponibili. Saltandola a 610, la posizione rimane nella Sala antica e il percorso riparte da lì alle 10:10. Il completamento può avvenire prima della fine consigliata, purché non preceda l'inizio calcolato.

Torna alla pianificazione conserva lo storico e consente di modificare la coda e l'uscita. Dopo un avanzamento l'ingresso è bloccato: il nuovo punto di partenza è la posizione e l'ora effettiva registrata. Prima del primo avanzamento l'ingresso resta modificabile. Per riavviare la visita, la coda deve nuovamente essere non vuota e compatibile.

Le sale e le sessioni sono identità distinte: una sala può comparire insieme a una sessione ospitata nella stessa sala, ma la stessa sala o sessione non può ricomparire nella coda o nello storico. Ogni istanza mantiene un unico stato in memoria; ricaricare la pagina ripristina la configurazione iniziale. Il catalogo è validato prima del montaggio e i dati non validi generano `Invalid_argument`.
