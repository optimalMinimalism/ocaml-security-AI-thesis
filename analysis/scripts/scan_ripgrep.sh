#!/usr/bin/env bash
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
PROJECT_ROOT="$(CDPATH= cd -- "$SCRIPT_DIR/../.." && pwd)"
DATASET_ROOT="$PROJECT_ROOT/dataset"
OUTPUT="$PROJECT_ROOT/analysis/results/ripgrep/findings.txt"

mkdir -p "$(dirname -- "$OUTPUT")"

cd "$DATASET_ROOT"

# rg returns status 1 when no line matches; that is a valid empty scan result.
set +e
rg \
  --hidden \
  --no-heading \
  --line-number \
  --color never \
  --ignore-case \
  --glob '!analysis/**' \
  --glob '*.ml' \
  --glob '*.mli' \
  --glob '*.json' \
  --glob '*.opam' \
  --glob '**/dune' \
  --glob '**/dune-project' \
  -e 'Sys\.command' \
  -e 'Unix\.exec' \
  -e 'Unix\.create_process' \
  -e '/bin/sh' \
  -e 'sh[[:space:]]+-c' \
  -e 'Marshal\.from_' \
  -e 'Random\.' \
  -e 'open_in' \
  -e 'open_out' \
  -e 'Unix\.openfile' \
  -e 'Unix\.unlink' \
  -e 'Unix\.rename' \
  -e 'Unix\.symlink' \
  -e 'Filename\.temp_file' \
  -e 'password' \
  -e 'token' \
  -e 'secret' \
  -e 'api[_-]?key' \
  -e 'Buffer\.add' \
  -e 'Unix\.select' \
  . > "$OUTPUT"
status=$?
set -e

if [ "$status" -gt 1 ]; then
  exit "$status"
fi

printf 'ripgrep results written to %s\n' "$OUTPUT"
