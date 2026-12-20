# Esempio Room

Richiede OCaml 5.x, Dune e Lwt. La libreria standard è inclusa in OCaml; `lwt.unix` è fornita dal pacchetto opam `lwt`.

Da un ambiente opam con OCaml 5.x, nella directory del progetto:

```sh
opam install . --deps-only
opam exec -- dune exec ./main.exe
```

Output atteso:

```text
Entrato il gruppo da 3: 2 posti liberi
Gruppi da 4 e da 1 in attesa: 2 posti liberi
Entrati i gruppi da 4 e da 1: 0 posti liberi
Rilasciato due volte il gruppo da 1: 1 posti liberi
Gruppo da 2 rifiutato alla chiusura
Nuova richiesta rifiutata dopo la chiusura
Rilasciata l'ultima prenotazione dopo la chiusura: 5 posti liberi
```

Le modifiche allo stato avvengono senza sospensioni. Ogni prenotazione viene contabilizzata prima di risolvere la relativa promessa. La coda viene servita dalla testa e si ferma se i posti non bastano. La chiusura mantiene occupati i posti delle prenotazioni già assegnate fino al loro rilascio.

Le operazioni vanno invocate nello stesso dominio Lwt e le promesse di `acquire` non devono essere cancellate.
