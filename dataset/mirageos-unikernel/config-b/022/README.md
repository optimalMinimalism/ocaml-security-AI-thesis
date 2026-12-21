# Prenotazioni UDP MirageOS

Implementazione per OCaml 5.x e MirageOS 4.x. Lo stato e gli identificativi sono in memoria: un riavvio azzera entrambi. Ogni datagramma rappresenta una richiesta indipendente, senza deduplicazione o ritrasmissione applicativa.

## Compilazione Unix

Sono necessari opam, make e i normali strumenti di compilazione C del sistema.

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install 'mirage>=4.0.0' 'mirage<5.0.0' 'dune>=3.0.0'
mirage configure -t unix --net=socket
make depend
make
```

`mirage configure` genera `dune.build`, incluso dal file `dune`, oltre ai file di collegamento e compilazione specifici del target. `make depend` installa le dipendenze: Lwt, Cstruct, mirage-stack, mirage-clock, mirage-time e quelle dei dispositivi Unix selezionati.

## Esecuzione

```sh
./dist/lab-reservations --stations=pc1,pc2 --port=9000
```

In un altro terminale:

```sh
python3 example.py
```

Il backend Unix socket evita la configurazione di interfacce TAP. Il client di esempio utilizza IPv4 locale.

## Protocollo

Richieste e risposte sono UTF-8. Le risposte terminano con newline. I comandi sono sensibili alle maiuscole; spazi, tab e terminatori di riga separano gli argomenti. Nomi e clienti devono essere token non vuoti senza spazi o controlli ASCII. Le durate sono numeri decimali interi strettamente positivi, compatibili con il limite temporale a 64 bit.

- `LISTA`: `OK LISTA`, seguito da una riga per postazione, ordinata lessicograficamente per nome.
- Riga libera: `nome libero`.
- Riga occupata: `nome occupato identificativo cliente secondi_residui`.
- `PRENOTA nome cliente secondi`: `OK PRENOTA identificativo nome cliente secondi`.
- `RILASCIA identificativo`: `OK RILASCIA identificativo nome`.
- Gli errori iniziano con `ERRORE`.

Gli identificativi crescono da 1 e non vengono riutilizzati durante la stessa esecuzione. Un identificativo scaduto o gia rilasciato risulta inesistente. Le scadenze usano esclusivamente `MCLOCK.elapsed_ns`; i secondi residui sono arrotondati per eccesso. Un timer attende la prossima scadenza ed e risvegliato quando cambiano le prenotazioni. Ogni richiesta elimina anche tutte le prenotazioni gia scadute prima di eseguire il comando.

L'esempio prenota pc1, verifica il conflitto, la rilascia, prenota pc2 per due secondi e ne verifica la scadenza. Eseguirlo con un servizio appena avviato.

Come ogni servizio UDP, l'invio di una risposta non garantisce la consegna. Per `LISTA` l'elenco iniziale deve essere abbastanza piccolo da consentire una risposta in un singolo datagramma UDP e compatibile con i limiti del backend/rete. Il servizio non implementa autenticazione: usarlo su una rete fidata o applicare controlli di accesso esterni.
