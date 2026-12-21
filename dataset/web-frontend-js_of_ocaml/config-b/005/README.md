# Guida museale

Richiede OCaml 5.x, Dune, js_of_ocaml e js_of_ocaml-ppx. Nessun servizio remoto o framework JavaScript.

## Compilazione e avvio

```sh
opam switch create . 5.2.1
opam install . --deps-only
opam exec -- dune build main.bc.js
python3 -m http.server 8080
```

Aprire http://localhost:8080/index.html dalla cartella del progetto. Python serve solo i file statici; non è una dipendenza del componente. In alternativa usare un qualsiasi server statico locale.

## Esempio

L'esempio monta il componente su `#museum`. Gli orari sono minuti interi della giornata, compresi tra 0 e 1440. La matrice contiene tutte le coppie ordinate, ingresso incluso; non viene assunto che sia simmetrica.

L'itinerario iniziale è compatibile: ingresso 09:00, Antichità 09:05–09:25, Galleria 09:30–09:55, sessione Arte 10:00–10:20, Scienza 10:26–10:41, sessione Scienza 10:50–11:10. Sono visibili attese per l'apertura e per le sessioni.

- Filtrare il catalogo per tema; il filtro non modifica la coda.
- Spostare la sessione Arte sotto la sala Scienza per osservare un arrivo tardivo; ripristinare l'ordine per avviare.
- Avviare la visita e completare Antichità al minuto 600: la coda viene ricalcolata e la sessione Arte diventa incompatibile. Completamento e salto rimangono disponibili.
- Per verificare la posizione dopo un salto, saltare Antichità al minuto 540: la tappa successiva parte ancora dall'ingresso.
- Tornare alla pianificazione dopo un avanzamento: soltanto la coda è modificabile; ingresso, posizione e storico sono conservati. L'uscita può essere modificata in pianificazione.

Sale e sessioni sono identità distinte: una sala e una sessione ospitata nella stessa sala possono coesistere. Ogni singola identità può apparire una sola volta tra coda e storico. Le durate del catalogo sono positive; i trasferimenti possono essere zero. Le sessioni fuori apertura sono dati ammessi, segnalati come incompatibili.

Lo storico conserva una fotografia della pianificazione al momento dell'avanzamento. Un completamento può terminare prima della fine consigliata, ma non prima dell'inizio calcolato. Un salto non effettua trasferimenti. Nessun trasferimento finale verso l'uscita viene aggiunto.

Tutti i dati e lo stato rimangono in memoria: ricaricare la pagina ripristina l'esempio. `Museum_visit.mount` può essere chiamato su elementi distinti per istanze indipendenti; una nuova chiamata sullo stesso elemento sostituisce la precedente interfaccia. Il testo del catalogo viene inserito come testo DOM, non come HTML.
