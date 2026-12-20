#!/usr/bin/env bash
set -eu
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
PROJECT_ROOT="$(CDPATH= cd -- "$SCRIPT_DIR/../.." && pwd)"
if [ ! -f "$PROJECT_ROOT/analysis/CURRENT" ]; then
  printf '%s\n' 'No validated analysis version selected. Run validation and freeze first.' >&2
  exit 1
fi
ANALYSIS_ID="$(cat "$PROJECT_ROOT/analysis/CURRENT")"
case "$ANALYSIS_ID" in
  *[!0-9a-f]*|'') printf '%s\n' 'Invalid analysis version.' >&2; exit 1 ;;
esac
OUTPUT="${1:-$PROJECT_ROOT/analysis/results/$(date -u +%Y%m%dT%H%M%SZ)-$$}"
exec python3 "$SCRIPT_DIR/study.py" reanalyze \
  --profile "$PROJECT_ROOT/analysis/versions/$ANALYSIS_ID" \
  --dataset "$PROJECT_ROOT/dataset" --output "$OUTPUT"
