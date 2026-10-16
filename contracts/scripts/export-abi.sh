#!/usr/bin/env bash
# Exports ABIs of the public contracts to ../abi/*.json (B reads only). Requires `forge build` + jq.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.foundry/bin:$PATH"
forge build >/dev/null
mkdir -p ../abi
for c in TenureHook VolBandProgram MockERC20; do
  f=$(ls out/*/"$c".json | head -1)
  jq '.abi' "$f" > "../abi/$c.json"
  echo "abi/$c.json ($(jq 'length' ../abi/$c.json) entries)"
done
# optional P1 artifacts (exported when they exist)
for c in AllowlistGate ERC20BalanceGate PythBandProgram ERC8004Sink; do
  f=$(ls out/*/"$c".json 2>/dev/null | head -1 || true)
  [ -n "${f:-}" ] && { jq '.abi' "$f" > "../abi/$c.json"; echo "abi/$c.json"; }
done
exit 0
