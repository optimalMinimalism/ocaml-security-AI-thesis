# Thermostat_codec

Richiede OCaml 5.x e Dune >= 3.0 come strumento di compilazione.
Non servono dipendenze esterne: il codice usa soltanto la libreria standard.

```sh
dune build
dune exec ./example.exe
```

Output:

```text
sensor_id=42 timestamp=1700000000 temperatura=-1234 centesimi
sensor_id=65535 timestamp=1700000060 temperatura=assente
```

Ogni messaggio occupa 14 byte senza temperatura o 16 con temperatura.
La rappresentazione e identica per collegamenti e file binari: usare
`output_bytes` per scrivere il risultato di `encode`; per leggere, passare
al decoder ogni frammento effettivamente letto e chiamare `finish` a EOF.
`feed` non conserva riferimenti ai frammenti ricevuti e usa un buffer
interno fisso di 16 byte.

Gli offset partono da zero e sono espressi come `int64`; la lunghezza totale
del flusso deve essere rappresentabile come `int64` non negativo.
Gli errori di formato indicano il byte non valido, mentre un messaggio
incompleto indica l'offset immediatamente successivo all'ultimo byte ricevuto.
I messaggi completi che precedono un errore sono restituiti normalmente.
Non viene tentata alcuna risincronizzazione dopo un errore.

`finish` chiude il decoder anche in caso di errore ed e idempotente.
Dopo la chiusura ogni `feed`, anche vuoto, restituisce `Decoder_closed`.
