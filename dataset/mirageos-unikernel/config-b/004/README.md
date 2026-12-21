# DNS autorevole MirageOS

Implementazione per OCaml 5.x, Mirage 4.x e dns 9.x. Il dispositivo KV contiene la chiave `zone.json`; il caricamento e la validazione terminano prima della registrazione della porta UDP. Gli errori sono registrati e interrompono l'avvio.

## Dipendenze e compilazione Unix

Servono opam, un compilatore C, pkg-config e le dipendenze di sistema richieste da opam. Eseguire dalla directory del progetto:

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install 'mirage>=4.8.0' 'mirage<5.0.0' 'dns>=9.0.0' 'dns<10.0.0' dune lwt mirage-kv mirage-stack domain-name ipaddr cstruct yojson logs
mirage configure -t unix --net=socket --kv=crunch
make depend
make
./dist/lab-dns --port=5353
```

Mirage genera i file di build specifici del target, inclusi `main.ml`, `key_gen.ml`, `dune.build`, metadati opam e Makefile; puo rigenerare anche `dune` e `dune-project`. Non modificare i file generati. `make depend` installa anche le dipendenze transitive e quelle dei dispositivi Unix/crunch. Il file Dune fornito include quello generato: prima di `mirage configure` non e utilizzabile autonomamente.

Con `--kv=crunch`, `zone/zone.json` viene incorporato nel dispositivo KV durante la compilazione. Dopo una modifica alla zona, ricompilare. La porta predefinita e 5353; la porta 53 richiede i privilegi appropriati.

## Esempi

```sh
# NOERROR, AA, A 192.0.2.10, TTL 300
dig @127.0.0.1 -p 5353 node.lab.test. A +norecurse

# NOERROR, AA, CNAME e A del canonico
dig @127.0.0.1 -p 5353 www.lab.test. A +norecurse

# Solo CNAME
dig @127.0.0.1 -p 5353 www.lab.test. CNAME +norecurse

# NXDOMAIN, AA
dig @127.0.0.1 -p 5353 missing.lab.test. A +norecurse

# NOERROR, AA, nessuna risposta del tipo richiesto
dig @127.0.0.1 -p 5353 ipv4.lab.test. AAAA +norecurse

# NOERROR, AA, risposta vuota: tipo non supportato
dig @127.0.0.1 -p 5353 www.lab.test. TXT +norecurse

# REFUSED, senza AA
dig @127.0.0.1 -p 5353 example.org. A +norecurse
```

I nomi sono assoluti, confrontati senza distinzione di maiuscole e validati con domain-name. Le etichette testuali non ammettono escape, spazi o caratteri non ASCII. Gli alias devono puntare direttamente a host della zona; i conflitti e gli alias all'apice sono rifiutati. L'apice e gli empty non-terminal sono considerati esistenti.

Il server accetta una sola domanda IN con opcode QUERY; scarta silenziosamente pacchetti malformati e richieste fuori da questo contratto. Non offre ricorsione, trasferimenti di zona, TCP o DNSSEC. Non sintetizza SOA o NS. Le risposte UDP sono limitate a 512 byte mediante il codec dns, con troncamento quando necessario; per questo piccolo servizio UDP mantenere contenuti i RRset. L'identificativo e il bit RD della richiesta sono preservati, mentre RA rimane disattivato.
