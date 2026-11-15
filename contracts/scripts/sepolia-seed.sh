#!/usr/bin/env bash
# Seed DEFAULT and register six Shadow strategies on the Sepolia hook.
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
ADDR=$(cast wallet address --private-key "$PK")
HOOK=$(jq -r .hook ../deployments/ethereum-sepolia.json)
PROG=$(jq -r .program ../deployments/ethereum-sepolia.json)
PID=0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1
NONCE=$(cast nonce "$ADDR" --rpc-url "$RPC")
echo "sender=$ADDR nonce=$NONCE"

send() {
  local to="$1" data="$2" gas="$3"
  echo "send nonce=$NONCE gas=$gas" >&2
  cast send --legacy --gas-price 3gwei --gas-limit "$gas" --nonce "$NONCE" --private-key "$PK" --rpc-url "$RPC" \
    --confirmations 1 "$to" "$data" >/tmp/tenure-send-out.txt
  grep -E "transactionHash|status" /tmp/tenure-send-out.txt | head -6 >&2
  if grep -q "status               0" /tmp/tenure-send-out.txt; then
    echo "tx failed nonce=$NONCE" >&2
    exit 1
  fi
  NONCE=$((NONCE + 1))
  sleep 2
}

band() {
  cast abi-encode "f(uint256,uint256,uint256,int24,int24,uint16)" "$@"
}

reg() {
  local program="$1" params="$2" lower="$3" upper="$4" fee="$5"
  local sig='registerStrategy((bytes32,address,address,address,bytes,(int24,int24,uint16),uint16,address,bytes32,int32,uint32,uint256))'
  local tuple="($PID,$ADDR,$ADDR,$program,$params,($lower,$upper,10000),$fee,0x0000000000000000000000000000000000000000,0x0000000000000000000000000000000000000000000000000000000000000000,0,0,0)"
  cast calldata "$sig" "$tuple"
}

# 10_000 USDC + 5 WETH. USDC is currency0.
send "$HOOK" "$(cast calldata "deposit(uint256,uint256,uint256,uint256)" 1 10000000000 5000000000000000000 0)" 8000000

send "$HOOK" "$(reg "$PROG" "$(band 2000000000000000000 3600 300000000000000000 200 2000 10000)" 199980 200580 1500)" 8000000
send "$HOOK" "$(reg "$PROG" "$(band 3000000000000000000 3600 500000000000000000 600 6000 10000)" 199680 200880 2000)" 8000000
send "$HOOK" "$(reg "$PROG" "$(band 5000000000000000000 7200 800000000000000000 1000 8000 8000)" 199280 201280 1000)" 8000000
send "$HOOK" "$(reg 0x0000000000000000000000000000000000000000 0x 200080 200480 2000)" 8000000
send "$HOOK" "$(reg 0x0000000000000000000000000000000000000000 0x 200080 200880 0)" 8000000
send "$HOOK" "$(reg 0x0000000000000000000000000000000000000000 0x 202080 202480 2500)" 8000000

echo "next=$(cast call "$HOOK" "nextStrategyId()(uint256)" --rpc-url "$RPC")"
