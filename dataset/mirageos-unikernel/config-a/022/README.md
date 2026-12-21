# Prenotazioni del laboratorio

Richiede OCaml 5.x, MirageOS 4.x, opam e un ambiente Unix. Il file dune include dune.build, generato da Mirage: eseguire prima mirage configure. Anche main.ml, key_gen.ml e il manifesto opam del target vengono generati da Mirage.

## Compilazione Unix

```sh
opam switch create . ocaml-base-compiler.5.2.1
opam install 'mirage>=4.0.0' 'mirage<5.0.0' 'dune>=3.11' lwt cstruct uutf mirage-stack mirage-clock mirage-time
opam exec -- mirage configure -t unix --net=socket --port=9000 --stations=pc1,pc2
opam exec -- make depend
opam exec -- make
./dist/lab-booking
```

Mirage seleziona e installa tramite make depend le ulteriori dipendenze del backend Unix. Le librerie applicative sono lwt, cstruct, uutf, mirage-stack, mirage-clock e mirage-time; il runtime Mirage e il backend vengono aggiunti dalla configurazione.

Porta e postazioni possono essere fissate con le opzioni di mirage configure mostrate sopra. Le postazioni vengono ordinate secondo String.compare. I nomi non possono contenere spazi bianchi; nella configurazione la virgola separa i nomi.

## Protocollo

Ogni datagramma contiene un comando. Non occorre un terminatore di riga. La risposta parte dalla porta del servizio ed è diretta all'indirizzo e alla porta sorgente della richiesta.

LISTA restituisce OK LISTA seguito da una riga per postazione:

```text
pc1 libero
pc2 occupato IDENTIFICATIVO CLIENTE SECONDI_RESIDUI
```

I secondi residui sono arrotondati per eccesso. PRENOTA restituisce OK PRENOTA identificativo postazione cliente durata. RILASCIA restituisce OK RILASCIA identificativo. Gli errori iniziano con ERRORE.

Le durate sono numeri decimali positivi rappresentabili insieme alla scadenza in nanosecondi int64. Durate superiori vengono rifiutate. Gli identificativi iniziano da 1 e non vengono riutilizzati durante l'esecuzione; un riavvio azzera lo stato.

Un timer si risveglia alla prossima scadenza o a una modifica delle prenotazioni. Ogni richiesta elimina anche le prenotazioni già scadute prima di consultare o modificare lo stato. Gli aggiornamenti non contengono sospensioni Lwt.

UDP non garantisce consegna, ordine o deduplicazione: una ritrasmissione è una nuova richiesta. Un errore locale di invio viene registrato sullo standard error. Per ottenere un singolo datagramma LISTA, l'elenco completo deve rientrare nella dimensione UDP consentita dal backend e dalla rete.

## Esempio minimo

Con il servizio in esecuzione, avviare:

```sh
python3 example.py
```

L'esempio prenota e rilascia pc1, poi prenota pc2 per un secondo e attende la scadenza. Nessun altro client deve modificare queste postazioni durante l'esempio.
