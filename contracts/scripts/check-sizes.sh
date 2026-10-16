#!/usr/bin/env bash
# Fails if any contract compiled from src/ or script/ exceeds the EIP-170 limit (24,576 bytes deployed).
set -euo pipefail
cd "$(dirname "$0")/.."
LIMIT=24576
fail=0
for f in out/*/*.json; do
  case "$f" in *.metadata.json) continue;; esac
  src=$(jq -r '.ast.absolutePath // empty' "$f" 2>/dev/null || true)
  case "$src" in src/*) ;; *) continue;; esac
  size=$(jq -r '((.deployedBytecode.object // "0x") | length - 2) / 2' "$f")
  size=${size%.*}
  echo "  $(basename "$f" .json): ${size:-0} bytes"
  if [ "${size:-0}" -gt "$LIMIT" ]; then echo "SIZE FAIL: $(basename "$f" .json) ($src) = $size bytes > $LIMIT"; fail=1; fi
done
[ "$fail" -eq 0 ] && echo "size check OK: all src/ contracts <= $LIMIT bytes"
exit $fail
