#!/usr/bin/env bash
# Broadcast SepoliaDemo. Reads priv_key from ../.env. Never prints the key.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a
# shellcheck disable=SC1091
source ../.env
set +a
if [[ -z "${priv_key:-}" ]]; then
  echo "priv_key is empty in ../.env" >&2
  exit 1
fi
RPC="${ETH_SEPOLIA_RPC:-https://ethereum-sepolia-rpc.publicnode.com}"
forge script script/SepoliaDemo.s.sol:SepoliaDemo --rpc-url "$RPC" --broadcast --slow -vv
