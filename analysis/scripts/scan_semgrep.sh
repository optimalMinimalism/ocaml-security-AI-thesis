#!/usr/bin/env bash
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
PROJECT_ROOT="$(CDPATH= cd -- "$SCRIPT_DIR/../.." && pwd)"
DATASET_ROOT="$PROJECT_ROOT/dataset"
RULES_DIR="$PROJECT_ROOT/analysis/rules"
OUTPUT="$PROJECT_ROOT/analysis/results/semgrep/findings.json"

mkdir -p "$(dirname -- "$OUTPUT")"
SEMGREP_STATE_DIR="$(mktemp -d /tmp/ocaml-semgrep.XXXXXX)"
trap 'rm -rf "$SEMGREP_STATE_DIR"' EXIT

cd "$DATASET_ROOT"
SEMGREP_SETTINGS_FILE="$SEMGREP_STATE_DIR/settings.yaml" \
SEMGREP_LOG_FILE="$SEMGREP_STATE_DIR/semgrep.log" \
semgrep \
  --config "$RULES_DIR" \
  --json \
  --metrics off \
  --no-git-ignore \
  --exclude analysis \
  . > "$OUTPUT"

printf 'Semgrep results written to %s\n' "$OUTPUT"
