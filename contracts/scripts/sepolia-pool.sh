#!/usr/bin/env bash
# Mint, approve, and create the demo pool on the already deployed Sepolia hook.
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
WETH=$(jq -r .weth ../deployments/ethereum-sepolia.json)
USDC=$(jq -r .usdc ../deployments/ethereum-sepolia.json)
NONCE=$(cast nonce "$ADDR" --rpc-url "$RPC")
echo "sender=$ADDR nonce=$NONCE hook=$HOOK"

send() {
  local to="$1" data="$2" gas="$3"
  echo "send nonce=$NONCE to=$to gas=$gas" >&2
  cast send --legacy --gas-price 3gwei --gas-limit "$gas" --nonce "$NONCE" --private-key "$PK" --rpc-url "$RPC" \
    --confirmations 1 "$to" "$data" >/tmp/tenure-send-out.txt
  grep -E "transactionHash|status" /tmp/tenure-send-out.txt | head -10 >&2
  if grep -q "status               0" /tmp/tenure-send-out.txt; then
    echo "tx failed" >&2
    exit 1
  fi
  NONCE=$((NONCE + 1))
  sleep 2
}

MAX=115792089237316195423570985008687907853269984665640564039457584007913129639935
send "$WETH" "$(cast calldata "mint(address,uint256)" "$ADDR" 1000000000000000000000)" 400000
send "$USDC" "$(cast calldata "mint(address,uint256)" "$ADDR" 2000000000000)" 400000
send "$WETH" "$(cast calldata "approve(address,uint256)" "$HOOK" "$MAX")" 400000
send "$USDC" "$(cast calldata "approve(address,uint256)" "$HOOK" "$MAX")" 400000

SIG='createPool((address,address,int24,uint24,uint160,bool,bool,uint32,uint8,uint8,int24,uint16,uint8,uint16,uint16,uint16,uint16,uint256,(uint32,uint32,int128,int128,uint32,uint32,uint16,uint32,uint32,int128,uint32,uint16,uint32,uint256,uint256,uint8,uint16,uint32,uint32),(int24,int24,int24,uint32),uint256,uint256,uint256,uint256))'
TUPLE='(0x82D2C7168a98cfD53BA2cb33B6175fB0a45879bE,0xc6c7e9785adac4087fc871d58e1258f31fa92256,10,3000,1768834045779052043454760588947210,true,true,600,16,0,0,3000,8,4000,2500,3000,1000,10000000000,(24,12,2000000000000000000,1500000000000000000,300,400,5500,600,24,0,1000,5000,12,1000000000,25000000,8,5000,96,3600),(20,4000,2000,60),1000000,1000000,0,0)'
DATA=$(cast calldata "$SIG" "$TUPLE")
send "$HOOK" "$DATA" 15000000
echo "pools=$(cast call "$HOOK" "getPoolIds()(bytes32[])" --rpc-url "$RPC")"
echo "next=$(cast call "$HOOK" "nextStrategyId()(uint256)" --rpc-url "$RPC")"
