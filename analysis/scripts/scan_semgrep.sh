#!/usr/bin/env bash
set -eu
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
printf '%s\n' 'Using the canonical paired Semgrep/ripgrep protocol; separate legacy scans are retired.' >&2
exec "$SCRIPT_DIR/scan_all.sh" "$@"
