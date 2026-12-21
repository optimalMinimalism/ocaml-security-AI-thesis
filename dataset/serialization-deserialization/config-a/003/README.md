# Thermostat_codec

Richiede OCaml 5.x e Dune 3.x come strumento di compilazione. Il codice usa soltanto la libreria standard OCaml: non servono dipendenze esterne.

Eseguire l'esempio:

```sh
dune exec ./example.exe
```

L'esempio codifica due misure, divide i 30 byte risultanti in tre frammenti da 5, 12 e 13 byte, ricostruisce le misure e verifica la chiusura.

Il decoder mantiene un buffer fisso di 16 byte. Gli offset degli errori sono assoluti, espressi come int64 e numerati da zero. Il timestamp con il bit più significativo impostato viene rifiutato perché non rappresentabile come int64 non negativo. I messaggi completi precedenti a un errore rimangono nel risultato di feed.

finish chiude il decoder anche quando restituisce un errore. Qualsiasi successiva chiamata a feed o finish restituisce Decoder_closed.
