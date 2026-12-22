# Ntp_packet

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: il modulo usa esclusivamente la libreria standard. Dune è soltanto lo strumento di compilazione.

```sh
dune build
dune exec ./main.exe
```

Output:

```text
Trasmissione Unix: 1700000000.500000
```

Uso del modulo:

```ocaml
let result = Ntp_packet.parse ~reference_unix:1700000000. datagram
```

I timestamp conservano le componenti originali in `raw.seconds` e `raw.fraction`; `unix` contiene la conversione opzionale. L'era è scelta separatamente per ogni timestamp. I valori Unix usano la precisione disponibile nei float OCaml, senza conversioni di fuso orario o gestione aggiuntiva dei leap second.

Il parser conserva reference identifier ed eventuale coda come stringhe binarie. Non interpreta estensioni, non verifica autenticazione e non valida semanticamente stratum, versione o modalità. Se entrambi gli input sono invalidi, l'errore sul riferimento non finito ha precedenza.
