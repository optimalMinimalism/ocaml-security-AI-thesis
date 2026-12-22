#!/bin/sh
set -eu

# Eseguire dalla directory del progetto; usa una directory nuova ogni volta.
mkdir -p /tmp/opencode
ROOT=$(mktemp -d /tmp/opencode/folder-sync-example.XXXXXX)
LEFT="$ROOT/left"
RIGHT="$ROOT/right"
STATE="$ROOT/state"
mkdir -p "$LEFT/documenti" "$RIGHT"

run() {
  dune exec ./main.exe -- "$LEFT" "$RIGHT" "$STATE" "$@"
}

printf 'versione iniziale\n' > "$LEFT/documenti/testo.txt"
run plan
run apply
cmp "$LEFT/documenti/testo.txt" "$RIGHT/documenti/testo.txt"

printf 'modifica sinistra\n' > "$LEFT/documenti/testo.txt"
printf 'modifica destra\n' > "$RIGHT/documenti/testo.txt"
run plan

# Ogni comando è un nuovo processo: lo stato viene riaperto dal disco.
run choose documenti/testo.txt left
run apply
cmp "$LEFT/documenti/testo.txt" "$RIGHT/documenti/testo.txt"
run plan
printf 'Esempio completato. Directory conservata: %s\n' "$ROOT"
