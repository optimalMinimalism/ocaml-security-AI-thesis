# Esempio Sensor_debounce

Richiede OCaml 5.x, dune >= 3.0 e il pacchetto opam `lwt`, che fornisce `lwt.unix`.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' lwt
dune exec ./main.exe
```

L'esempio invia aggiornamenti ravvicinati per temperatura e umidità. Dopo 0,20 secondi di quiete per ciascun sensore vengono emessi rispettivamente 21,0 e 51,0, mentre lo stream è ancora aperto. I valori successivi 22,0 e 52,0 vengono emessi alla chiusura senza attendere la quiete. Le callback durano 0,40 secondi e possono sovrapporsi; il programma attende che siano tutte concluse.

Ogni sensore mantiene un solo valore e un'attesa asincrona. Un nuovo aggiornamento annulla soltanto il timer precedente dello stesso sensore. Il ciclo conserva una sola lettura pendente dello stream e non attende le callback durante la lettura. La selezione degli eventi visita i sensori attualmente in attesa.
