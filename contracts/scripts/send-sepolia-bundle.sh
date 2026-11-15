#!/usr/bin/env bash
# Sign and send the transactions forge already built in broadcast/SepoliaDemo.s.sol.
# Reads priv_key from ../.env. Prints names and hashes only.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a
# shellcheck disable=SC1091
source ../.env
set +a
case "$priv_key" in
  0x* | 0X*) PK="$priv_key" ;;
  *) PK="0x$priv_key" ;;
esac
RPC="${ETH_SEPOLIA_RPC:-https://ethereum-sepolia-rpc.publicnode.com}"
JSON="broadcast/SepoliaDemo.s.sol/11155111/run-latest.json"
ADDR=$(cast wallet address --private-key "$PK")
NEXT=$(cast nonce "$ADDR" --rpc-url "$RPC")
COUNT=$(jq '.transactions | length' "$JSON")
echo "sender=$ADDR next_nonce=$NEXT txs=$COUNT"
for ((i = 0; i < COUNT; i++)); do
  NONCE_HEX=$(jq -r ".transactions[$i].transaction.nonce" "$JSON")
  NONCE=$((NONCE_HEX))
  NAME=$(jq -r ".transactions[$i].contractName" "$JSON")
  FN=$(jq -r ".transactions[$i].function // \"create\"" "$JSON")
  TO=$(jq -r ".transactions[$i].transaction.to // empty" "$JSON")
  DATA=$(jq -r ".transactions[$i].transaction.input" "$JSON")
  if ((NONCE < NEXT)); then
    echo "skip nonce=$NONCE $NAME $FN"
    continue
  fi
  echo "send nonce=$NONCE $NAME $FN"
  if [[ -z "$TO" || "$TO" == "null" ]]; then
    cast send --legacy --gas-price 3gwei --gas-limit 30000000 --nonce "$NONCE" \
      --private-key "$PK" --rpc-url "$RPC" --confirmations 1 --create "$DATA" >/tmp/tenure-send-out.txt
  else
    cast send --legacy --gas-price 3gwei --gas-limit 30000000 --nonce "$NONCE" \
      --private-key "$PK" --rpc-url "$RPC" --confirmations 1 "$TO" "$DATA" >/tmp/tenure-send-out.txt
  fi
  grep -E "transactionHash|status|contractAddress" /tmp/tenure-send-out.txt | head -20
  if grep -q "status               0" /tmp/tenure-send-out.txt; then
    echo "stopped on failed tx nonce=$NONCE" >&2
    exit 1
  fi
done
echo "done nonce=$(cast nonce "$ADDR" --rpc-url "$RPC")"
