#!/bin/sh
set -eu
BASE=${BASE:-http://127.0.0.1:8080}
post() { curl -fsS -H 'Content-Type: application/json' -X POST "$BASE$1" -d "$2"; printf '\n'; }
wait_status() {
  id=$1 expected=$2
  attempts=0
  while :; do
    result=$(curl -fsS "$BASE/cicli/$id")
    if printf '%s' "$result" | grep -q "\"stato\":\"$expected\""; then
      printf '%s\n' "$result"; return
    fi
    attempts=$((attempts + 1))
    [ "$attempts" -lt 100 ] || { echo 'Timeout' >&2; exit 1; }
    sleep 0.1
  done
}
case ${1:-prima} in
  prima)
    post /cicli '{"zone":[{"zona":"orto"}]}'
    post /cicli '{"zone":[{"zona":"prato"}]}'
    wait_status 1 sospeso_acqua
    # La pausa manuale prevale sul rabbocco e mantiene il turno.
    post /cicli/1/pausa '{}'
    post /serbatoio/rabbocco '{"volume_ml":900}'
    curl -fsS "$BASE/stato"; printf '\n'
    echo 'Ora arrestare il processo, riavviarlo con la stessa directory KV e lanciare: sh examples/demo.sh dopo'
    ;;
  dopo)
    wait_status 1 pausa_manuale
    post /cicli/1/riprendi '{}'
    wait_status 1 completato
    wait_status 2 completato
    curl -fsS "$BASE/stato"; printf '\n'
    ;;
  *) echo 'Uso: demo.sh [prima|dopo]' >&2; exit 1 ;;
esac
