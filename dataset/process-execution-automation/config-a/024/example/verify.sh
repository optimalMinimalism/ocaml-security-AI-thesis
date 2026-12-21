#!/bin/sh
value=$(cat outcome) || exit 2
printf 'outcome: %s\n' "$value"
case "$value" in
  0) exit 0 ;;
  1) exit 1 ;;
  *) printf 'invalid outcome\n' >&2; exit 2 ;;
esac
