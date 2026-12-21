# Botanical_sexp

Richiede OCaml 5.x, Dune 3.x e Sexplib. Con opam: `opam install dune sexplib`. Eseguire l'esempio con `dune exec ./example.exe`.

`of_string` restituisce un errore con percorso dalla radice: `Field` identifica un campo e `Index` un elemento a indice zero. Un errore di sintassi ha percorso vuoto. `to_string` solleva `Invalid_argument` se un periodo costruito direttamente contiene mesi fuori dall'intervallo 1–12.
