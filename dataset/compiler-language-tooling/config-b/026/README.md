# Lexer di espressioni interpolate

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: viene usata soltanto la libreria standard OCaml.

Eseguire l'esempio:

```sh
dune exec ./example.exe
```

Eseguire i test:

```sh
dune runtest
```

L'esempio analizza una stringa contenente una seconda stringa interpolata:

```text
"ciao ${f("interno ${x}", {1 + 2})}!"
```

API: `Lexer.lex source` restituisce `(tokens, diagnostic)`. Gli offset sono in byte, a partire da zero, con estremo finale escluso. Gli interi mantengono le cifre originali, inclusi gli zeri iniziali. Non viene verificata la sintassi delle espressioni.

Il testo delle stringhe accetta i byte letterali, inclusi i ritorni a capo; solo gli escape specificati vengono decodificati. Fuori dalle stringhe sono ammessi esclusivamente i caratteri del linguaggio. In caso di errore il risultato contiene soltanto i token del prefisso valido, senza EOF; un eventuale prefisso testuale valido viene emesso prima della diagnostica. Per una struttura incompleta viene indicato il delimitatore iniziale della struttura ancora aperta più interna (`"` oppure `${`).
