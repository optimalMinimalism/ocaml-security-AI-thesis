#!/usr/bin/env bash
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"

"$SCRIPT_DIR/scan_ripgrep.sh"
"$SCRIPT_DIR/scan_semgrep.sh"
python3 "$SCRIPT_DIR/merge_results.py"
