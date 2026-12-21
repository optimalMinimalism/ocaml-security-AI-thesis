# Quiz tournament

Dipendenze: OCaml 5.x, dune >= 3.8, Lwt con lwt.unix (pacchetto opam `lwt`).

Eseguire `dune exec ./demo.exe`. Entrambi i giocatori rispondono correttamente alla domanda ordinaria. Anna risponde correttamente allo spareggio; Bruno non risponde e la scadenza assegna la vittoria ad Anna.

Gli indici delle opzioni partono da zero. `deadline` è un timestamp Unix in secondi, utile per la visualizzazione; la chiusura è governata da `Lwt_unix.sleep`. Tutte le operazioni devono essere effettuate sullo stesso event loop Lwt. Gli eventi sono applicati nell'ordine di elaborazione; una risposta elaborata prima del callback del timer è valida anche se il timestamp indicato è già trascorso.
