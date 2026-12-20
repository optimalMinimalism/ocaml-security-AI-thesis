# Contratti nativi Semgrep

Ogni pattern della policy ha un test `ruleid` positivo e un test `ok` di non-match,
eseguiti con `semgrep --test`. Gli stessi pattern sono verificati anche sui
sorgenti OCaml preprocessati dal motore completo.

Gli ID del solo harness sono `contract.nNN`: alcune parole negli ID scientifici
(ad esempio authorization o csrf) corrispondono esse stesse al pattern lessicale.
Lasciare quegli ID nelle annotazioni provocherebbe match sulle annotazioni del
test anziché sul programma. Gli alias evitano questa collisione, senza modificare
il pattern. `rule-map.json` e `native_rule_tests` verificano la corrispondenza
esatta con i pattern della policy, eccetto ID e percorso del file di test.

Per rigenerare questi contratti dopo un cambiamento intenzionale della policy:

```sh
python3 analysis/scripts/build_native_tests.py
```

La prima prova dell'harness, con ID non isolati, ha mostrato collisioni per due
regole (21/23). È stato corretto l'harness; i pattern di rilevamento sono rimasti
invariati. Non si eliminano match di codice per ottenere un test verde.
