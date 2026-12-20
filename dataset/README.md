# Struttura del dataset

Ogni categoria mantiene al proprio interno i risultati storici e i nuovi risultati:

```text
dataset/<categoria>/
├── old/
│   ├── config-a/
│   ├── config-b/
│   ├── prompts/         # dove già presenti
│   └── log.xlsx         # dove già presente
├── config-a/<task-id>/
├── config-b/<task-id>/
├── prompts/<task-id>.txt
└── log.xlsx
```

`old/` conserva tutti i file preesistenti, inclusi documentazione, configurazioni,
file nascosti e registri, senza modificarne il contenuto. Le categorie restano
separate. I collegamenti relativi interni ai progetti rimangono validi; eventuali
percorsi storici riportati nei vecchi registri conservano la notazione originale.
Il vecchio registro globale è in `dataset/old/globalLog.xlsx`.

Le cartelle `config-a/` e `config-b/` esterne a `old/` raccolgono i nuovi risultati.
I nuovi identificativi proseguono oltre quelli già presenti nello storico.
Ogni batch ha un branch numerato, `batch-0001`, `batch-0002`, ecc.; i relativi
registri descrivono quel batch. Lo storico non viene incluso nei nuovi ZIP.

## Registri Excel

Ogni categoria ha un nuovo `log.xlsx`; `dataset/globalLog.xlsx` riepiloga tutte
le categorie del batch. I registri iniziano vuoti e vengono aggiornati quando
un risultato è salvato, senza ulteriori richieste al modello. Contengono una
riga per configurazione e task, con queste colonne:

- batch, categoria, task e configurazione;
- titolo, complessità, modello e reasoning effort;
- stato del risultato (`done` oppure `excluded`);
- percorsi del progetto, del prompt e delle note;
- data di completamento in UTC e stato della revisione manuale.

I percorsi partono dalla radice del repository. `done` indica un output salvato,
non il superamento di compilazione o test dinamici. I risultati esclusi rimangono
registrati. Le note di revisione si scrivono in `documentation/`; i nuovi Excel
sono registri derivati e non vanno modificati durante un batch in corso.

Ogni ZIP contiene i registri delle categorie abilitate e quello globale, con
hash verificati nel manifest. Un batch completo ha 65 prompt e 130 righe globali:
5 task per categoria, ciascuno con un risultato A e uno B, su 13 categorie abilitate.
