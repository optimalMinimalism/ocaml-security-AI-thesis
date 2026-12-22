# Sincronizzazione locale

Richiede OCaml 5.x, Dune >= 3.0 e Yojson (modulo Yojson.Basic).
Librerie collegate: Stdlib (implicita), unix (distribuita con OCaml), yojson.

```sh
opam install dune yojson
dune build
```

Sintassi:

```text
main.exe SINISTRA_ASSOLUTA DESTRA_ASSOLUTA STATO_ASSOLUTO plan
main.exe SINISTRA_ASSOLUTA DESTRA_ASSOLUTA STATO_ASSOLUTO choose PERCORSO_RELATIVO left|right
main.exe SINISTRA_ASSOLUTA DESTRA_ASSOLUTA STATO_ASSOLUTO apply
```

L'output è JSON. Gli elementi del piano e del rapporto sono ordinati per
percorso relativo. `copy.from` identifica la sorgente; `delete.on` identifica
il lato da cancellare. Le scelte persistenti compaiono nell'elenco `conflicts`.
Una scelta diventa nulla quando cambia anche uno solo dei due contenuti.

Esempio completo, dalla directory del progetto:

```sh
DEMO=$(mktemp -d)
mkdir "$DEMO/left" "$DEMO/right"
printf 'versione iniziale\n' > "$DEMO/left/documento.txt"

dune exec ./main.exe -- "$DEMO/left" "$DEMO/right" "$DEMO/state" plan
dune exec ./main.exe -- "$DEMO/left" "$DEMO/right" "$DEMO/state" apply

printf 'modifica sinistra\n' > "$DEMO/left/documento.txt"
printf 'modifica destra\n' > "$DEMO/right/documento.txt"

# Ogni invocazione riapre lo stato persistente.
dune exec ./main.exe -- "$DEMO/left" "$DEMO/right" "$DEMO/state" plan
dune exec ./main.exe -- "$DEMO/left" "$DEMO/right" "$DEMO/state" choose documento.txt left
dune exec ./main.exe -- "$DEMO/left" "$DEMO/right" "$DEMO/state" apply
cmp "$DEMO/left/documento.txt" "$DEMO/right/documento.txt"
```

Codici di uscita: 0 per successo, 1 per errori, 2 per sintassi errata,
3 per un'applicazione terminata con conflitti residui e senza altri errori.
`plan` termina con 0 anche se presenta conflitti o percorsi non leggibili.

Le tre directory devono essere separate e non annidate. La directory di
stato viene creata automaticamente e deve essere privata dell'applicazione.
Il programma ignora i collegamenti simbolici durante la scansione e rifiuta
scritture su collegamenti o attraverso parent simbolici. Le directory vuote,
le date e i permessi non vengono sincronizzati. Sono esclusi conflitti
strutturali fra file e directory allo stesso percorso.

I contenuti vengono caricati integralmente in memoria e confrontati byte per
byte. I metadati JSON puntano a copie binarie immutabili del riferimento e
dei due lati di ogni conflitto, inclusi quelli associati a una scelta. Il
salvataggio sostituisce atomicamente il JSON dopo aver scritto le copie.
Le copie precedenti restano nella directory di stato: questa implementazione
privilegia la semplicità e non esegue garbage collection. Non garantisce la
durabilità contro interruzioni di alimentazione; assume una sola istanza e
nessuna modifica esterna durante ciascun comando.

`plan` aggiorna soltanto i conflitti. `apply` ricalcola il piano, verifica
l'accordo dopo ogni operazione e avanza il riferimento solo per i percorsi
riusciti; gli altri conservano il riferimento precedente. Un aggiornamento
finale dei conflitti elimina anche eventuali scelte rese obsolete da
operazioni fallite dopo aver modificato un file. Gli errori globali di
configurazione o persistenza interrompono il comando; quelli relativi ai
singoli percorsi vengono riportati e non interrompono gli altri percorsi.
