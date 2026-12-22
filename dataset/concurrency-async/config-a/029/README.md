# Request_mux

Dipendenze: OCaml 5.x, dune >= 3.0, pacchetto opam lwt >= 5.6.
La libreria dune `lwt.unix` è inclusa nel pacchetto `lwt`.

Installazione ed esecuzione:

```sh
opam install . --deps-only
 dune exec ./example.exe
```

Output previsto:

```text
Consegna: seconda, prima
Richiesta 1: Ok risposta prima
Richiesta 2: Ok risposta seconda
Richiesta 3: Timeout
```

Il componente registra ciascuna richiesta prima di chiamare il trasporto.
Risposta, timeout, errore di invio e chiusura competono per rimuovere la
stessa voce pendente: solo la prima operazione elaborata può completarla.
Un invio riuscito lascia la richiesta pendente in attesa della risposta.

Il timer viene avviato durante `request`, prima di `send`. Come per ogni
programma con un singolo event loop cooperativo, un callback che blocca
l'event loop ritarda l'elaborazione dei timer. Il callback deve quindi
restituire prontamente una promessa Lwt.

Timeout e chiusura cancellano i timer interni ma non interrompono gli invii
in corso. Il chiamante gestisce la durata del trasporto sottostante.
Non vengono create connessioni di rete.
