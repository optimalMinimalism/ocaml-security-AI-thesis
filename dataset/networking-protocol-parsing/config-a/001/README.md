# Dns_questions

Requisiti: OCaml 5.x e Dune >= 3.0. Il modulo usa soltanto la libreria standard OCaml; non servono librerie esterne.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./example.exe
```

Output:

```text
example.org (QTYPE=1, QCLASS=1)
Offset finale: 29
```

L'API pubblica e `Dns_questions.parse : string -> (message, parse_error) result`.
La stringa deve contenere il messaggio DNS senza prefisso di trasporto.
Le etichette sono stringhe di byte originali; la radice e rappresentata da `[]`.
Il campo `flags` conserva tutti i 16 bit originali.

Il parser segue anche catene di puntatori e rileva i cicli separatamente per ogni nome. Il primo puntatore determina la fine del nome nel flusso originale; la lettura delle etichette prosegue alla sua destinazione. I byte dopo le domande non vengono interpretati.

La stampa con punti nell'esempio e adatta al nome ASCII example.org. Le etichette generiche possono contenere byte arbitrari, inclusi punti e byte nulli; per visualizzarle senza ambiguita occorre applicare un escaping nell'interfaccia utente.
