#!/usr/bin/env bash
# Deploy the remaining Sepolia contracts with cast. Tokens and VolBandProgram are already live.
# Reads priv_key from ../.env and prints addresses and hashes only.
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
PM=0xE03A1074c86CFeDd5C142C4F04F1a1536e203543
WETH=0xc6c7e9785adac4087fc871d58e1258f31fa92256
USDC=0x82D2C7168a98cfD53BA2cb33B6175fB0a45879bE
PROG=0x83ee93675B62c350bc0783224138181bB6ED4c1f
ADDR=$(cast wallet address --private-key "$PK")
echo "sender=$ADDR nonce=$(cast nonce "$ADDR" --rpc-url "$RPC")"

NONCE=$(cast nonce "$ADDR" --rpc-url "$RPC")

send_create() {
  local name="$1" data="$2"
  local est gas
  est=$(ETH_RPC_URL="$RPC" cast estimate --create "$data" || echo 40000000)
  gas=$((est + est / 5))
  if ((gas < est)); then gas=$est; fi
  echo "create $name nonce=$NONCE estimate=$est gas=$gas" >&2
  cast send --legacy --gas-price 3gwei --gas-limit "$gas" --nonce "$NONCE" --private-key "$PK" --rpc-url "$RPC" \
    --confirmations 1 --create "$data" >/tmp/tenure-send-out.txt
  grep -E "transactionHash|status|contractAddress" /tmp/tenure-send-out.txt | head -20 >&2
  if grep -q "status               0" /tmp/tenure-send-out.txt; then
    echo "create failed: $name" >&2
    exit 1
  fi
  NONCE=$((NONCE + 1))
  sleep 2
  grep "contractAddress" /tmp/tenure-send-out.txt | awk '{print $2}' >/tmp/tenure-last-addr
}

creation() {
  local name="$1" sig="$2"
  shift 2
  local byte args
  byte=$(forge inspect "$name" bytecode)
  args=$(cast abi-encode "$sig" "$@")
  printf '%s%s' "$byte" "${args#0x}"
}

if [[ -n "${ENGINE:-}" ]]; then
  echo "reuse engine=$ENGINE"
else
  ENG_DATA=$(creation EngineModule "constructor(address,address)" "$PM" "$PROG")
  send_create EngineModule "$ENG_DATA"
  ENGINE=$(cat /tmp/tenure-last-addr)
  echo "engine=$ENGINE"
fi

if [[ -n "${LEDGER:-}" ]]; then
  echo "reuse ledger=$LEDGER"
else
  LED_DATA=$(creation LedgerModule "constructor(address,address,address)" "$PM" "$PROG" "$ENGINE")
  send_create LedgerModule "$LED_DATA"
  LEDGER=$(cat /tmp/tenure-last-addr)
  echo "ledger=$LEDGER"
fi

if [[ -n "${STRATEGY:-}" ]]; then
  echo "reuse strategy=$STRATEGY"
else
  STR_DATA=$(creation StrategyModule "constructor(address,address,address)" "$PM" "$PROG" "$ENGINE")
  send_create StrategyModule "$STR_DATA"
  STRATEGY=$(cat /tmp/tenure-last-addr)
  echo "strategy=$STRATEGY"
fi

VIEW_DATA=$(creation ViewModule "constructor(address,address)" "$PM" "$PROG")
send_create ViewModule "$VIEW_DATA"
VIEWS=$(cat /tmp/tenure-last-addr)
echo "views=$VIEWS"

LEA_DATA=$(creation LeagueModule "constructor(address,address,address)" "$PM" "$PROG" "$ENGINE")
send_create LeagueModule "$LEA_DATA"
LEAGUE=$(cat /tmp/tenure-last-addr)
echo "league=$LEAGUE"

HOOK_BYTE=$(forge inspect TenureHook bytecode)
HOOK_ARGS=$(cast abi-encode "constructor(address,address,address,address,address,address)" "$PM" "$PROG" "$LEDGER" "$STRATEGY" "$LEAGUE" "$VIEWS")
HOOK_INIT="${HOOK_BYTE}${HOOK_ARGS#0x}"
MINED=$(cast create2 --deployer 0x4e59b44847b379578588920cA78FbF26c0B4956C --init-code "$HOOK_INIT" --ends-with 28C0)
SALT=$(echo "$MINED" | awk '/^Salt:/ {print $2}')
HOOK=$(echo "$MINED" | awk '/^Address:/ {print $2}')
echo "hook=$HOOK salt=$SALT"
FACTORY_DATA="${SALT}${HOOK_INIT#0x}"
echo "create2 hook nonce=$NONCE"
cast send --legacy --gas-price 3gwei --gas-limit 40000000 --nonce "$NONCE" --private-key "$PK" --rpc-url "$RPC" \
  --confirmations 1 0x4e59b44847b379578588920cA78FbF26c0B4956C "$FACTORY_DATA" >/tmp/tenure-send-out.txt
NONCE=$((NONCE + 1))
grep -E "transactionHash|status" /tmp/tenure-send-out.txt | head -10
if grep -q "status               0" /tmp/tenure-send-out.txt; then
  echo "hook create2 failed" >&2
  exit 1
fi
echo "hook_code=$(cast codesize "$HOOK" --rpc-url "$RPC")"

# Persist addresses for the follow-up calls. No keys.
jq -n \
  --arg weth "$WETH" --arg usdc "$USDC" --arg program "$PROG" \
  --arg engine "$ENGINE" --arg ledger "$LEDGER" --arg strategy "$STRATEGY" \
  --arg views "$VIEWS" --arg league "$LEAGUE" --arg hook "$HOOK" \
  '{chainId:11155111,poolManager:"0xE03A1074c86CFeDd5C142C4F04F1a1536e203543",weth:$weth,usdc:$usdc,program:$program,engine:$engine,ledger:$ledger,strategy:$strategy,views:$views,league:$league,hook:$hook}' \
  >../deployments/ethereum-sepolia.json
echo "wrote deployments/ethereum-sepolia.json"
