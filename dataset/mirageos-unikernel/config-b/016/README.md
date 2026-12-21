# Servizio di conversione MirageOS

Il servizio ascolta sulla porta TCP 7001. Ogni connessione ha uno stato indipendente, inizialmente `m` → `cm`. I comandi e le unità distinguono maiuscole e minuscole. I comandi sono terminati da LF o CRLF; una riga non terminata viene ignorata alla chiusura della connessione. I numeri accettano anche segno ed esponente decimale; valori non finiti o conversioni che producono un risultato non finito ricevono `ERROR valore`.

## Dipendenze e compilazione

Servono OCaml 5.x, opam, Dune, MirageOS, Lwt, Cstruct e mirage-stack. Per esempio, in uno switch opam con OCaml 5:

```sh
opam install dune mirage lwt cstruct mirage-stack
mirage configure -t unix
mirage build
```

`mirage configure` genera i file specifici del target, incluso il collegamento ai dispositivi di rete. Il file Dune incluso permette anche di compilare autonomamente il modulo del servizio con `dune build`; per ottenere l'unikernel collegato usare i comandi Mirage sopra. Avviare il binario Unix generato con la configurazione di rete adatta all'ambiente; la raggiungibilità della porta dipende dall'interfaccia Mirage configurata.

## Esempio con due connessioni

Con l'unikernel raggiungibile come `HOST`, aprire due terminali e lanciare in ciascuno `nc HOST 7001`. Le righe precedute da `>` sono inviate dal client; quelle precedute da `<` sono risposte del servizio.

Connessione 1:

```text
> UNITS km m
< OK
> CONVERT 1.5
< VALUE 1500.000000 m
> SHOW
< UNITS km m
> QUIT
< BYE
```

Connessione 2, anche contemporaneamente alla prima:

```text
> UNITS C F
< OK
> CONVERT 20
< VALUE 68.000000 F
> SHOW
< UNITS C F
> QUIT
< BYE
```
