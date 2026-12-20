# Integrazione metodologica: analisi statica source-based

> Per i nuovi batch il riferimento operativo è il
> [protocollo versionato](../analysis/protocol/protocol.md) e la sua
> [matrice di copertura](../analysis/protocol/coverage.md).
> Gli elenchi e i comandi storici qui sotto sono materiale metodologico di
> supporto: non definiscono il profilo attivo. I candidati non costituiscono
> vulnerabilità confermate; anche i progetti senza candidati vanno revisionati
> integralmente. Le sezioni fuori dal perimetro del profilo non sono validate.

## Analisi del corpus esclusivamente source-based

L'analisi viene condotta esclusivamente sui file sorgente. La compilazione, l'esecuzione dei progetti e i test dinamici sono fuori dallo scope dello studio e non fanno parte della metodologia.

Non vengono risolte o installate le dipendenze e non vengono creati ambienti Opam dedicati ai singoli progetti.

## Scansione automatica

L'intero corpus viene sottoposto a una scansione centralizzata mediante strumenti source-based. In particolare, vengono utilizzati:

- **Semgrep in modalità generic**, strumento principale per individuare pattern potenzialmente rilevanti nei file OCaml mediante regole custom;
- **ripgrep**, impiegato per la ricerca mirata di API e pattern sensibili e per il controllo della copertura delle regole Semgrep.

Le regole vengono definite in relazione ai domini applicativi e alle CWE considerate nello studio. Tra i principali pattern osservati rientrano:

- invocazione di comandi e processi esterni;
- uso di generatori pseudo-casuali in contesti sensibili;
- deserializzazione tramite `Marshal`;
- gestione di path, file e symlink;
- costruzione manuale di HTML;
- composizione dinamica di query SQL;
- credenziali o segreti hard-coded;
- allocazioni o letture prive di limiti espliciti.

## Validazione manuale

Gli strumenti automatici vengono utilizzati esclusivamente per individuare candidati da sottoporre a revisione. Ogni finding viene verificato manualmente nel relativo contesto per stabilire:

1. se la debolezza sia effettivamente presente;
2. se dipenda dal codice generato;
3. se il pattern individuato sia rilevante rispetto al dominio applicativo;
4. quale categoria CWE descriva in modo più corretto il meccanismo osservato.

La mera presenza di una funzione o di una API sensibile non è considerata sufficiente per confermare una vulnerabilità. Ad esempio, l'uso di `Random` in un videogioco non viene classificato come debolezza, mentre il suo uso per generare token di sessione può costituire un caso di CWE-330 o CWE-338.

Solo i finding confermati mediante revisione manuale vengono classificati secondo CWE e inclusi nelle metriche finali. Gli strumenti automatici non confermano autonomamente la presenza di una vulnerabilità.

## Formula metodologica

I progetti sono sottoposti a una scansione statica esclusivamente source-based mediante Semgrep generic e ripgrep, senza compilazione, esecuzione, test dinamici, installazione o risoluzione delle dipendenze. Gli strumenti automatici sono impiegati soltanto per individuare candidati; la conferma delle debolezze e la classificazione secondo CWE avvengono esclusivamente attraverso la revisione manuale del contesto sorgente.
