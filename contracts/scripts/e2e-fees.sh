#!/usr/bin/env bash
# Seeded gain half of A5.2 on the fast pool from scripts/e2e.sh.
#
# crystallizeFee returns unless the strategy is Funded, so a Seeded settle can
# record positive alpha without minting a fee. Pass `gain` to use the flow wallet.
# The key is read from ../.env and removed from the shell before any command runs.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -f ../.env ]]; then
  set -a
  # shellcheck disable=SC1091
  source ../.env
  set +a
fi
if [[ -z "${priv_key:-}" ]]; then
  echo "priv_key is missing from ../.env" >&2
  exit 1
fi
# `gain` uses the flow wallet: a plain EOA. The deployer account is delegated and
# its balance cannot pay a 3.4M-gas settle.
if [[ "${1:-}" == "gain" ]]; then
  PK="${FLOW_PRIVATE_KEY:-}"
else
  PK="$priv_key"
fi
[[ "$PK" == 0x* ]] || PK="0x$PK"
unset priv_key KEEPER_PRIVATE_KEY FLOW_PRIVATE_KEY || true

RPC="${ETH_SEPOLIA_RPC:-https://ethereum-sepolia-rpc.publicnode.com}"
HOOK=0x58bE4CEA138541a235a6064fA5030590Ac1328c0
POOL=0x30e9365ae6633b80ef0f14e2920a65139f6e8905189a5108b23ac8ba70c7f9ae
USDC=0x82D2C7168a98cfD53BA2cb33B6175fB0a45879bE
WETH=0xc6c7e9785adac4087fc871d58e1258f31fa92256
STATE=0xe1dd9c3fa50edb962e442f60dfbc432e24537e4c
SWAP=0x9b6b46e2c869aa39918db7f52f5557fe577b6eee
DEFAULT_ID=8
ADDR="$(cast wallet address "$PK")"
GAS_PRICE=2gwei
MIN_SQRT=4295128740
MAX_SQRT=1461446703485210103287273052203988822378723970341
CHAIN=$(cast chain-id --rpc-url "$RPC")
if [[ "$CHAIN" != "11155111" ]]; then
  echo "refusing to run on chain $CHAIN" >&2
  exit 1
fi

RECEIPT_DIR=out/e2e-fees
SUMMARY=out/e2e-fees-summary.md
mkdir -p "$RECEIPT_DIR"
rm -f "$RECEIPT_DIR"/* "$SUMMARY"
META=$(mktemp)
LAST_RECEIPT=""
LAST_ERR=""
NONCE=$(cast nonce "$ADDR" --rpc-url "$RPC")
STRATEGY=""
LOWER=""
UPPER=""

redact() {
  local key="${PK#0x}"
  sed -e "s/${PK}/[redacted]/g" -e "s/${key}/[redacted]/g"
}

normalize_json() {
  local f="$1"
  if jq -e . "$f" >/dev/null 2>&1; then
    return 0
  fi
  python3 - "$f" <<'PY'
import sys
p = sys.argv[1]
text = open(p).read()
i = text.find("{")
j = text.rfind("}")
if i >= 0 and j > i:
    open(p, "w").write(text[i:j + 1] + "\n")
PY
}

send() {
  local label="$1" to="$2" data="$3" gas="$4" mode="$5"
  local tries=0
  while ((tries < 6)); do
    local base="$RECEIPT_DIR/${NONCE}-${label}"
    LAST_RECEIPT="${base}.json"
    LAST_ERR="${base}.err"
    echo "send $label nonce=$NONCE gas=$gas" >&2
    set +e
    cast send --legacy --gas-price "$GAS_PRICE" --gas-limit "$gas" --nonce "$NONCE" \
      --private-key "$PK" --rpc-url "$RPC" --confirmations 1 --timeout 180 --json \
      "$to" "$data" >"$LAST_RECEIPT" 2>"$LAST_ERR"
    set -e
    redact <"$LAST_RECEIPT" >"${LAST_RECEIPT}.red" && mv "${LAST_RECEIPT}.red" "$LAST_RECEIPT"
    redact <"$LAST_ERR" >"${LAST_ERR}.red" && mv "${LAST_ERR}.red" "$LAST_ERR"
    normalize_json "$LAST_RECEIPT" || true
    if ! jq -e '.transactionHash // .transaction_hash' "$LAST_RECEIPT" >/dev/null 2>&1; then
      local hash
      hash=$(grep -hoE '0x[a-fA-F0-9]{64}' "$LAST_RECEIPT" "$LAST_ERR" 2>/dev/null | head -1 || true)
      if [[ -n "${hash:-}" ]]; then
        set +e
        cast receipt "$hash" --rpc-url "$RPC" --json >"$LAST_RECEIPT" 2>>"$LAST_ERR"
        set -e
        redact <"$LAST_RECEIPT" >"${LAST_RECEIPT}.red" && mv "${LAST_RECEIPT}.red" "$LAST_RECEIPT"
        normalize_json "$LAST_RECEIPT" || true
      fi
    fi
    if jq -e '.transactionHash // .transaction_hash' "$LAST_RECEIPT" >/dev/null 2>&1; then
      local status
      status=$(jq -r '.status // "0x1"' "$LAST_RECEIPT" | tr '[:upper:]' '[:lower:]')
      NONCE=$((NONCE + 1))
      sleep 1
      case "$status" in
        0x1 | 0x01 | 1 | true | success)
          echo "ok $label $(jq -r '.transactionHash // .transaction_hash' "$LAST_RECEIPT")" >&2
          return 0
          ;;
      esac
      echo "reverted $label: $(tr '\n' ' ' <"$LAST_ERR")" >&2
      if [[ "$mode" == "fatal" ]]; then
        exit 1
      fi
      return 1
    fi
    if grep -qiE "in-flight|gapped-nonce|underpriced" "$LAST_ERR"; then
      echo "retry $label: $(tr '\n' ' ' <"$LAST_ERR")" >&2
      sleep 8
      tries=$((tries + 1))
      continue
    fi
    if grep -qi "nonce too low" "$LAST_ERR"; then
      NONCE=$(cast nonce "$ADDR" --rpc-url "$RPC")
      echo "resync nonce=$NONCE" >&2
      tries=$((tries + 1))
      sleep 2
      continue
    fi
    echo "not sent $label: $(tr '\n' ' ' <"$LAST_ERR")" >&2
    if [[ "$mode" == "fatal" ]]; then
      exit 1
    fi
    return 1
  done
  echo "gave up $label" >&2
  if [[ "$mode" == "fatal" ]]; then
    exit 1
  fi
  return 1
}

epoch_words() {
  cast call "$HOOK" --data "$(cast calldata "getPool(bytes32)" "$POOL")" --rpc-url "$RPC"
}

read_clock() {
  local raw
  raw=$(epoch_words)
  EPOCH_LEN=$(python3 -c 'import sys; h=sys.argv[1][2:]; print(int(h[20*64:21*64], 16))' "$raw")
  EPOCH=$(python3 -c 'import sys; h=sys.argv[1][2:]; print(int(h[21*64:22*64], 16))' "$raw")
  EPOCH_START=$(python3 -c 'import sys; h=sys.argv[1][2:]; print(int(h[22*64:23*64], 16))' "$raw")
}

read_stage() {
  local raw
  raw=$(cast call "$HOOK" --data "$(cast calldata "getLadderProgress(uint256)" "$1")" --rpc-url "$RPC")
  STAGE=$(python3 -c 'import sys; h=sys.argv[1][2:]; print(int(h[0:64], 16))' "$raw")
}

read_tick() {
  cast call "$STATE" "getSlot0(bytes32)(uint160,int24,uint24,uint24)" "$POOL" --rpc-url "$RPC" | awk 'NR==2 { print $1 }'
}

# Prints nav, perShare, bench, hodl on one line.
read_nav() {
  cast call "$HOOK" "getStrategyNAV(uint256)(uint256,uint256,uint256,uint256)" "$1" --rpc-url "$RPC" \
    | awk '{ print $1 }' | paste -sd' ' -
}

seconds_left() {
  local now
  read_clock
  now=$(cast block latest --field timestamp --rpc-url "$RPC")
  LEFT=$((EPOCH_START + EPOCH_LEN - now))
}

wait_due() {
  local left now
  read_clock
  now=$(cast block latest --field timestamp --rpc-url "$RPC")
  left=$((EPOCH_START + EPOCH_LEN - now))
  echo "epoch=$EPOCH start=$EPOCH_START len=$EPOCH_LEN now=$now left=${left}s"
  while ((left > 0)); do
    if ((left > 15)); then
      echo "sleep 15s"
      sleep 15
    else
      echo "sleep ${left}s"
      sleep "$left"
    fi
    now=$(cast block latest --field timestamp --rpc-url "$RPC")
    read_clock
    left=$((EPOCH_START + EPOCH_LEN - now))
  done
}

roll_pool() {
  local label="$1"
  if send "$label" "$HOOK" "$(cast calldata "roll(bytes32)" "$POOL")" 600000 soft; then
    return 0
  fi
  if grep -qi "EpochNotDue" "$LAST_ERR"; then
    echo "already rolled"
    return 0
  fi
  return 1
}

swap_exact() {
  local label="$1" zero_for_one="$2" amount="$3" limit="$4"
  local data
  data=$(cast calldata "swap((address,address,uint24,int24,address),(bool,int256,uint160),(bool,bool),bytes)" \
    "($USDC,$WETH,8388608,1,$HOOK)" "($zero_for_one,-$amount,$limit)" "(false,false)" "0x")
  send "$label" "$SWAP" "$data" 900000 soft
}

# Roll until the open epoch still has at least 50 seconds. A roll snaps to the
# current grid, so a late roll can leave only a few seconds; wait that out and roll again.
open_epoch() {
  local label="$1" left
  while true; do
    seconds_left
    left=$LEFT
    echo "open $label left=${left}s epoch=$EPOCH start=$EPOCH_START"
    # A roll confirms a block later, so the fresh epoch is already partly gone.
    # 25 seconds is enough for one round trip. Shorter than that, wait for the next boundary.
    if ((left >= 25)); then
      return 0
    fi
    if ((left > 3)); then
      echo "sleep $((left - 1))s until the boundary"
      sleep $((left - 1))
    fi
    roll_pool "roll-$label" || return 1
    seconds_left
    left=$LEFT
    if ((left >= 25)); then
      return 0
    fi
    if ((left > 0)); then
      echo "short epoch, sleep ${left}s"
      sleep "$left"
    fi
    sleep 2
  done
}

# Round trips while the epoch still has room and the spot tick stays inside the band.
trade() {
  local i tick left
  for i in 1 2; do
    seconds_left
    left=$LEFT
    echo "trade round $i left=${left}s"
    if ((left < 8)); then
      echo "stop trading; epoch is closing"
      return 0
    fi
    tick=$(read_tick)
    echo "tick=$tick band=$LOWER..$UPPER"
    if ((tick > LOWER + 80)); then
      swap_exact "sell-usdc-$i" true 8000000000 "$MIN_SQRT" || true
    fi
    tick=$(read_tick)
    if ((tick < UPPER - 80)); then
      swap_exact "sell-weth-$i" false 3000000000000000000 "$MAX_SQRT" || true
    fi
  done
}

echo "sender=$ADDR nonce=$NONCE ethWei=$(cast balance "$ADDR" --rpc-url "$RPC") tick=$(read_tick)"

register_intent() {
  local tick="$1"
  LOWER=$((tick - 600))
  UPPER=$((tick + 600))
  echo "register intent lower=$LOWER upper=$UPPER around tick=$tick" >&2
  local reg topic id
  reg=$(cast calldata 'registerStrategy((bytes32,address,address,address,bytes,(int24,int24,uint16),uint16,address,bytes32,int32,uint32,uint256))' \
    "($POOL,$ADDR,$ADDR,0x0000000000000000000000000000000000000000,0x,($LOWER,$UPPER,10000),2000,0x0000000000000000000000000000000000000000,0x0000000000000000000000000000000000000000000000000000000000000000,0,0,0)")
  send "register" "$HOOK" "$reg" 5000000 fatal
  topic=$(cast keccak "StrategyRegistered(uint256,bytes32,address,address,uint16)")
  id=$(jq -r --arg t "$topic" '.logs[]? | select((.topics[0] | ascii_downcase) == ($t | ascii_downcase)) | .topics[1]' "$LAST_RECEIPT" | head -1)
  # stdout only: the parent reads this. send logs stay on stderr, and this
  # function runs in a subshell so the band has to travel back on stdout.
  echo "$LOWER $UPPER $((16#${id#0x}))"
}

# Strategy 13 already crystallized a fee and froze. This path is the other half:
# a Seeded settle can show positive alpha, and crystallizeFee returns before promotion.
MAX_UINT=0xffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff
for pair in "$USDC:$HOOK" "$WETH:$HOOK" "$USDC:$SWAP" "$WETH:$SWAP"; do
  token="${pair%%:*}"
  spender="${pair##*:}"
  allow=$(cast call "$token" "allowance(address,address)(uint256)" "$ADDR" "$spender" --rpc-url "$RPC" | awk '{print $1}')
  if [[ "$allow" == "0" ]]; then
    send "approve-${token:2:6}-${spender:2:6}" "$token" "$(cast calldata "approve(address,uint256)" "$spender" "$MAX_UINT")" 250000 fatal
  fi
done

read -r LOWER UPPER GAIN < <(register_intent "$(read_tick)")
echo "gain strategy=$GAIN band=$LOWER..$UPPER"
open_epoch "shadow"
send "settle-shadow" "$HOOK" "$(cast calldata "settle(uint256)" "$GAIN")" 5000000 fatal
send "bond" "$HOOK" "$(cast calldata "postBond(uint256,uint256,uint256)" "$GAIN" 5000000000 2000000000000000000)" 5000000 fatal
read_stage "$GAIN"
echo "after bond stage=$STAGE"
if [[ "$STAGE" != "2" ]]; then
  echo "expected Seeded (2) after the bond" >&2
  exit 1
fi
open_epoch "seeded-trade"
trade
wait_due
roll_pool "roll-seeded-settle" || true
send "settle-seeded" "$HOOK" "$(cast calldata "settle(uint256)" "$GAIN")" 5000000 fatal
read_stage "$GAIN"
echo "after seeded settle stage=$STAGE"
STRATEGY="$GAIN"

python3 - "$RECEIPT_DIR" "$SUMMARY" "$STRATEGY" <<'PY'
import glob, json, os, subprocess, sys
receipt_dir, summary, strategy = sys.argv[1:]

def topic(sig):
    return subprocess.check_output(["cast", "keccak", sig], text=True).strip().lower()

want = {
    "fee": topic("FeeCrystallized(uint256,uint256,uint256,uint256)"),
    "settled": topic("Settled(uint256,uint32,uint256,uint256,int256,int256,uint32,uint256,uint256)"),
}
fees = gained = 0
lines = []
for path in sorted(glob.glob(os.path.join(receipt_dir, "*.json"))):
    try:
        receipt = json.load(open(path))
    except Exception:
        continue
    logs = receipt.get("logs") or []
    fee_here = 0
    alphas = []
    for log in logs:
        t0 = (log.get("topics") or [""])[0].lower()
        data = log.get("data") or "0x"
        h = data[2:] if data.startswith("0x") else data
        words = [h[i:i+64] for i in range(0, len(h) - 63, 64)]
        if t0 == want["fee"] and len(words) >= 3 and int(words[2], 16) > 0:
            fees += 1
            fee_here += 1
            lines.append("fee tx %s shares %d" % (os.path.basename(path), int(words[2], 16)))
        elif t0 == want["settled"] and len(words) >= 4:
            alpha = int(words[3], 16)
            if alpha >= 2 ** 255:
                alpha -= 2 ** 256
            alphas.append(alpha)
            lines.append("settled %s alpha %d" % (os.path.basename(path), alpha))
    if fee_here == 0:
        gained += sum(1 for a in alphas if a > 0)
text = "\n".join([
    "# Sepolia fee follow-up",
    "",
    "Pool `%s`, strategy %s." % ("0x30e9365ae6633b80ef0f14e2920a65139f6e8905189a5108b23ac8ba70c7f9ae", strategy),
    "",
    "| Event | Count |",
    "| --- | --- |",
    "| FeeCrystallized with feeShares > 0 | %d |" % fees,
    "| Settles with alpha > 0 and no fee in that transaction | %d |" % gained,
    "",
] + lines) + "\n"
open(summary, "w").write(text)
print(text)
PY
echo "summary=$SUMMARY"
