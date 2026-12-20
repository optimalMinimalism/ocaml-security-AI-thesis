# Revisione del batch prima della pubblicazione

Ogni batch completa 65 prompt e 130 risultati, con quattro task standard e uno
complesso per categoria, ciascuno eseguito nelle configurazioni A e B.
Le coppie completate vengono committate sul branch numerato del batch e inviate
a GitHub in gruppi. Al termine viene creato e verificato lo ZIP locale.

Il caricamento finale richiede una conferma esplicita nella chat Telegram
abbinata. Il messaggio mostra il commit finale, il collegamento alla cronologia
GitHub, la destinazione privata e lo SHA-256 dello ZIP.

- **Approva upload** autorizza soltanto quel batch, commit, archivio, versione
  dell'analisi e destinazione.
- **Non caricare** conserva lo ZIP localmente e termina la sessione.
- Riprendere una pausa o ritentare un errore non approva la pubblicazione.

File modificati, artefatti non committati o un commit finale non inviato bloccano
la conferma. Una modifica dell'archivio, del commit o della destinazione richiede
una nuova approvazione. I tentativi di trasferimento possono riusare una conferma
valida soltanto per contenuti invariati, senza rigenerazioni.

Nella modalità singolo batch non viene avviato un altro batch dopo la decisione
finale. La revisione dei commit e l'approvazione dell'upload non sostituiscono
la revisione scientifica delle singole CWE: le schede e i relativi vincoli
statistici restano separati.
