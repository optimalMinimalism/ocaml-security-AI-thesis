# DNS autorevole MirageOS

Implementazione per OCaml 5.x e MirageOS 4.x, con API `Dns.Packet` moderna (`decode` su stringhe ed `encode ~proto`). La zona viene letta integralmente prima della registrazione della callback UDP. Un errore JSON, KV, di indirizzo o di configurazione viene registrato e impedisce l'avvio del servizio.

## Dipendenze e compilazione Unix

Servono opam, un compilatore C e le dipendenze di sistema richieste da opam.

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install mirage dune lwt mirage-runtime mirage-kv mirage-stack dns domain-name ipaddr cstruct yojson logs
mirage configure -t unix
make depend
make
```

Mirage genera i file di integrazione del target, fra cui il programma di avvio, i metadati opam, il Makefile e le regole Dune del target. Il `dune` fornito descrive i moduli applicativi; `mirage configure` può rigenerarlo: conservare `runtime` fra i moduli applicativi se si personalizzano le regole generate. Non aggiungere manualmente i moduli generati al sorgente `unikernel.ml`.

Avvio con lo stack socket Unix:

```sh
./dist/lab-dns --port=5353
```

`kv_ro "zone"` include la directory `zone` tramite il dispositivo KV scelto da Mirage; dopo aver cambiato il JSON, ricompilare quando il backend incorpora i dati nel binario.

## Verifica

```sh
dig @127.0.0.1 -p 5353 server.lab.test. A +noedns
# NOERROR, AA, A 192.0.2.10, TTL 300

dig @127.0.0.1 -p 5353 www.lab.test. AAAA +noedns
# NOERROR, AA, CNAME server.lab.test. e AAAA 2001:db8::10

dig @127.0.0.1 -p 5353 missing.lab.test. A +noedns
# NXDOMAIN, AA, nessuna risposta

dig @127.0.0.1 -p 5353 ipv4.lab.test. AAAA +noedns
# NOERROR, AA, nessuna risposta

dig @127.0.0.1 -p 5353 example.org. A +noedns
# REFUSED, senza AA
```

I confronti ignorano maiuscole e minuscole. L'apice della zona e gli antenati intermedi dei nomi configurati esistono anche senza indirizzi. Le query CNAME su host canonici e gli altri tipi su host canonici producono NODATA. Un alias restituisce il CNAME anche per tipi diversi da A e AAAA, come previsto dalla risoluzione DNS; per A e AAAA aggiunge gli indirizzi del target nella sezione Answer.

Il server conserva l'identificativo e il bit RD, imposta QR e AA per le risposte IN interne alla zona e non offre ricorsione. Pacchetti malformati, risposte in ingresso, opcode diversi da QUERY e pacchetti con un numero di domande diverso da uno vengono scartati. Non vengono offerti TCP, DNSSEC, EDNS o cache negativa SOA. Le risposte superiori al limite UDP classico vengono troncate su confini di record e marcate TC; mantenere piccole le liste di indirizzi per questo servizio esclusivamente UDP.
