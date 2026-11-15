#!/usr/bin/env bash
# A5.2 — drive a second Sepolia pool on the deployed hook for up to 8 real epochs.
#
# priv_key is read from ../.env and passed only to cast. It is never printed.
# cast cannot warp Sepolia, so each epoch waits on block.timestamp.
#
# Tick spacing is 1, not 10. A v4 pool id is
# keccak256(currency0, currency1, dynamic fee 0x800000, tickSpacing, hook).
# Spacing 10 with the mock USDC/WETH pair and this hook is already
# deployments/ethereum-sepolia.json (epochLength 600, n1=24). createPool on
# that key reverts PoolExists. Spacing 1 is the other legal spacing that keeps
# tick 200280, the spacing-10 target grid below, and policy widths 20/4000.
# The script refuses to broadcast createPool if the computed pool id is live.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="${HOME}/.foundry/bin:${PATH}"

# shellcheck disable=SC1091
source ../.env
if [[ -z "${priv_key:-}" ]]; then
  echo "priv_key is empty in ../.env" >&2
  exit 1
fi
case "$priv_key" in
  0x* | 0X*) PK="$priv_key" ;;
  *) PK="0x$priv_key" ;;
esac
unset priv_key KEEPER_PRIVATE_KEY FLOW_PRIVATE_KEY

RPC="${ETH_SEPOLIA_RPC:-https://ethereum-sepolia-rpc.publicnode.com}"
TICK_SPACING=1
TICK=200280
# TickMath.getSqrtPriceAtTick(200280), same value SepoliaDemo encodes.
SQRT_PRICE=1768834045779052043454760588947211
EPOCHS=8
GAS=8000000
APPROVE_GAS=500000
# Sensor 1e6 each + 4 registration bonds (25e6) + 4 postBonds (5000e6 USDC, 2 WETH).
NEED_USDC=20101000000
NEED_WETH=8000000000001000000
BOND_USDC=5000000000
BOND_WETH=2000000000000000000
MAX_UINT=115792089237316195423570985008687907853269984665640564039457584007913129639935
ZERO=0x0000000000000000000000000000000000000000
ZERO32=0x0000000000000000000000000000000000000000000000000000000000000000

if ! ADDR=$(cast wallet address --private-key "$PK" 2>/dev/null); then
  echo "could not derive the sender address" >&2
  exit 1
fi

HOOK=$(jq -r .hook ../deployments/ethereum-sepolia.json)
WETH=$(jq -r .weth ../deployments/ethereum-sepolia.json)
USDC=$(jq -r .usdc ../deployments/ethereum-sepolia.json)
PROG=$(jq -r .program ../deployments/ethereum-sepolia.json)

usdc_l=$(printf '%s' "$USDC" | tr '[:upper:]' '[:lower:]')
weth_l=$(printf '%s' "$WETH" | tr '[:upper:]' '[:lower:]')
if [[ "$usdc_l" > "$weth_l" ]]; then
  echo "USDC is not below WETH, so currency0 would not be the quote" >&2
  exit 1
fi

CHAIN=$(cast chain-id --rpc-url "$RPC")
if [[ "$CHAIN" != "11155111" ]]; then
  echo "expected Ethereum Sepolia (11155111), rpc returned $CHAIN" >&2
  exit 1
fi

mkdir -p out/e2e-receipts
RECEIPT_DIR="out/e2e-receipts"
SUMMARY="out/e2e-summary.md"
META="out/e2e-meta.txt"
ALL_IDS=()
PROG_IDS=()
INTENT_ID=""
POOL=""
WROTE=0
LAST_RECEIPT=""
LAST_ERR=""
EPOCH_LEN=""
EPOCH=""
EPOCH_START=""
STAGE=""
ELIGIBLE=""

TOPIC_POOL=$(cast keccak "PoolCreated(bytes32,address,address,address,int24,uint24,bool,uint256)")
TOPIC_REG=$(cast keccak "StrategyRegistered(uint256,bytes32,address,address,uint16)")
TOPIC_PROMOTED=$(cast keccak "Promoted(uint256,uint8,uint8)")
TOPIC_FEE=$(cast keccak "FeeCrystallized(uint256,uint256,uint256,uint256)")
TOPIC_SETTLED=$(cast keccak "Settled(uint256,uint32,uint256,uint256,int256,int256,uint32,uint256,uint256)")
TOPIC_FROZEN=$(cast keccak "Frozen(uint256,uint8)")
TOPIC_SLASHED=$(cast keccak "Slashed(uint256,uint256)")
EPOCH_NOT_DUE=$(cast sig "EpochNotDue()")

redact() {
  local key="${PK#0x}"
  sed -e "s/${PK}/[redacted]/g" -e "s/${key}/[redacted]/g"
}

redact_file() {
  local f="$1" tmp
  [[ -f "$f" ]] || return 0
  tmp=$(mktemp "${RECEIPT_DIR}/redact.XXXXXX")
  redact <"$f" >"$tmp" || true
  mv "$tmp" "$f"
}

hex_word() {
  local h="${1#0x}" idx="$2" start
  start=$((idx * 64))
  printf '%d\n' "$((16#${h:$start:64}))"
}

stage_name() {
  case "$1" in
    0) echo None ;;
    1) echo Shadow ;;
    2) echo Seeded ;;
    3) echo Funded ;;
    4) echo Frozen ;;
    5) echo Retired ;;
    *) echo "$1" ;;
  esac
}

# lower upper, matching SepoliaDemo._around (Solidity division toward zero).
around() {
  local offset="$1" width="$2" mid lower
  mid=$((TICK + offset))
  lower=$((mid - width / 2))
  echo "$lower $((lower + width))"
}

band() {
  cast abi-encode "f(uint256,uint256,uint256,int24,int24,uint16)" "$@"
}

reg() {
  local program="$1" params="$2" lower="$3" upper="$4" fee="$5"
  local sig='registerStrategy((bytes32,address,address,address,bytes,(int24,int24,uint16),uint16,address,bytes32,int32,uint32,uint256))'
  local tuple="($POOL,$ADDR,$ADDR,$program,$params,($lower,$upper,10000),$fee,$ZERO,$ZERO32,0,0,0)"
  cast calldata "$sig" "$tuple"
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

# mode is fatal or soft. A mined transaction always consumes the local nonce.
send() {
  local label="$1" to="$2" data="$3" gas="$4" mode="$5"
  local base="$RECEIPT_DIR/${NONCE}-${label}"
  LAST_RECEIPT="${base}.json"
  LAST_ERR="${base}.err"
  echo "send $label nonce=$NONCE gas=$gas"
  set +e
  cast send --legacy --gas-price 3gwei --gas-limit "$gas" --nonce "$NONCE" \
    --private-key "$PK" --rpc-url "$RPC" --confirmations 1 --timeout 180 --json \
    "$to" "$data" >"$LAST_RECEIPT" 2>"$LAST_ERR"
  set -e
  redact_file "$LAST_RECEIPT"
  redact_file "$LAST_ERR"
  normalize_json "$LAST_RECEIPT" || true
  if ! jq -e '.transactionHash // .transaction_hash' "$LAST_RECEIPT" >/dev/null 2>&1; then
    local hash
    hash=$(grep -hoE '0x[a-fA-F0-9]{64}' "$LAST_RECEIPT" "$LAST_ERR" 2>/dev/null | head -1 || true)
    if [[ -n "${hash:-}" ]]; then
      set +e
      cast receipt "$hash" --rpc-url "$RPC" --json >"$LAST_RECEIPT" 2>>"$LAST_ERR"
      set -e
      redact_file "$LAST_RECEIPT"
      redact_file "$LAST_ERR"
      normalize_json "$LAST_RECEIPT" || true
    fi
  fi
  if jq -e '.transactionHash // .transaction_hash' "$LAST_RECEIPT" >/dev/null 2>&1; then
    local status
    status=$(jq -r '.status // "0x1"' "$LAST_RECEIPT" | tr '[:upper:]' '[:lower:]')
    NONCE=$((NONCE + 1))
    sleep 2
    case "$status" in
      0x1 | 0x01 | 1 | true | success)
        echo "ok $label $(jq -r '.transactionHash // .transaction_hash' "$LAST_RECEIPT")"
        return 0
        ;;
    esac
    echo "reverted $label: $(tr '\n' ' ' <"$LAST_ERR")"
    if [[ "$mode" == "fatal" ]]; then
      exit 1
    fi
    return 1
  fi
  echo "not sent $label: $(tr '\n' ' ' <"$LAST_ERR")"
  if [[ "$mode" == "fatal" ]]; then
    exit 1
  fi
  return 1
}

read_epoch() {
  local raw
  if ! raw=$(cast call "$HOOK" --data "$(cast calldata "getPool(bytes32)" "$POOL")" --rpc-url "$RPC" 2>"$RECEIPT_DIR/call.err"); then
    redact_file "$RECEIPT_DIR/call.err"
    echo "getPool failed: $(tr '\n' ' ' <"$RECEIPT_DIR/call.err")"
    return 1
  fi
  EPOCH_LEN=$(hex_word "$raw" 20)
  EPOCH=$(hex_word "$raw" 21)
  EPOCH_START=$(hex_word "$raw" 22)
}

read_progress() {
  local id="$1" raw
  STAGE=""
  ELIGIBLE=""
  if ! raw=$(cast call "$HOOK" --data "$(cast calldata "getLadderProgress(uint256)" "$id")" --rpc-url "$RPC" 2>"$RECEIPT_DIR/call.err"); then
    redact_file "$RECEIPT_DIR/call.err"
    echo "getLadderProgress $id failed: $(tr '\n' ' ' <"$RECEIPT_DIR/call.err")"
    return 1
  fi
  STAGE=$(hex_word "$raw" 0)
  ELIGIBLE=$(hex_word "$raw" 15)
}

block_ts() {
  local tries=0 out
  while ((tries < 5)); do
    if out=$(cast block latest --field timestamp --rpc-url "$RPC" 2>/dev/null); then
      printf '%s\n' "$out"
      return 0
    fi
    tries=$((tries + 1))
    sleep 3
  done
  echo "block timestamp unread" >&2
  return 1
}

wait_until_due() {
  local tries=0 now due left spins=0
  EPOCH_START=""
  while ((tries < 5)); do
    if read_epoch; then
      break
    fi
    tries=$((tries + 1))
    sleep 5
  done
  if [[ -z "$EPOCH_START" ]]; then
    echo "epoch clock unread; sleeping 60s"
    sleep 60
    return 0
  fi
  if ! now=$(block_ts); then
    echo "timestamp unread; sleeping 60s"
    sleep 60
    return 0
  fi
  due=$((EPOCH_START + EPOCH_LEN))
  echo "epoch=$EPOCH start=$EPOCH_START len=$EPOCH_LEN now=$now due=$due"
  while ((now < due)); do
    left=$((due - now))
    if ((left > 20)); then
      left=20
    fi
    if ((left < 1)); then
      left=1
    fi
    echo "sleep ${left}s"
    sleep "$left"
    if ! now=$(block_ts); then
      spins=$((spins + 1))
      echo "timestamp unread ($spins)"
      if ((spins >= 10)); then
        return 0
      fi
      sleep 12
      continue
    fi
    spins=0
  done
}

roll_pool() {
  local n="$1" attempt
  for attempt in 1 2 3 4 5; do
    wait_until_due
    if send "roll-${n}-${attempt}" "$HOOK" "$(cast calldata "roll(bytes32)" "$POOL")" "$GAS" soft; then
      return 0
    fi
    if grep -qi "EpochNotDue" "$LAST_ERR" || grep -q "$EPOCH_NOT_DUE" "$LAST_ERR"; then
      echo "roll not due; sleep 12s"
      sleep 12
      continue
    fi
    echo "roll reverted; continue epoch $n"
    return 1
  done
  echo "roll gave up on epoch step $n"
  return 1
}

log_topic() {
  local file="$1" topic="$2"
  jq -r --arg t "$topic" '
    [.logs[]? | select((.topics[0] | ascii_downcase) == ($t | ascii_downcase)) | .topics[1]] | first // empty
  ' "$file"
}

allowance_of() {
  cast call "$1" "allowance(address,address)(uint256)" "$ADDR" "$HOOK" --rpc-url "$RPC" | awk '{print $1}'
}

token_balance() {
  cast call "$1" "balanceOf(address)(uint256)" "$ADDR" --rpc-url "$RPC" | awk '{print $1}'
}

ge() {
  python3 -c 'import sys; sys.exit(0 if int(sys.argv[1]) >= int(sys.argv[2]) else 1)' "$1" "$2"
}

write_summary() {
  if [[ "$WROTE" == "1" ]]; then
    return 0
  fi
  if ! ls "$RECEIPT_DIR"/*.json >/dev/null 2>&1; then
    return 0
  fi
  WROTE=1
  TOPIC_PROMOTED="$TOPIC_PROMOTED" TOPIC_FEE="$TOPIC_FEE" TOPIC_SETTLED="$TOPIC_SETTLED" \
    TOPIC_FROZEN="$TOPIC_FROZEN" TOPIC_SLASHED="$TOPIC_SLASHED" \
    python3 - "$RECEIPT_DIR" "$SUMMARY" "$META" <<'PY'
import glob, json, os, sys

receipt_dir, summary_path, meta_path = sys.argv[1:]
topics = {
    "promoted": os.environ["TOPIC_PROMOTED"].lower(),
    "fee": os.environ["TOPIC_FEE"].lower(),
    "settled": os.environ["TOPIC_SETTLED"].lower(),
    "frozen": os.environ["TOPIC_FROZEN"].lower(),
    "slashed": os.environ["TOPIC_SLASHED"].lower(),
}

def words(data):
    if not data or data == "0x":
        return []
    h = data[2:] if data.startswith("0x") else data
    return [h[i:i + 64] for i in range(0, len(h) - 63, 64)]

def i256(word):
    v = int(word, 16)
    if v >= 2 ** 255:
        v -= 2 ** 256
    return v

def topic0(log):
    ts = log.get("topics") or []
    return ts[0].lower() if ts else ""

promoted = fees = gained = frozen = slashed = 0
for path in sorted(glob.glob(os.path.join(receipt_dir, "*.json"))):
    try:
        receipt = json.load(open(path))
    except Exception:
        continue
    if not isinstance(receipt, dict):
        continue
    logs = receipt.get("logs") or []
    fee_here = 0
    settled_here = []
    for log in logs:
        t0 = topic0(log)
        w = words(log.get("data") or "0x")
        if t0 == topics["promoted"] and len(w) >= 2 and int(w[1], 16) == 3:
            promoted += 1
        elif t0 == topics["fee"] and len(w) >= 3 and int(w[2], 16) > 0:
            fees += 1
            fee_here += 1
        elif t0 == topics["frozen"]:
            frozen += 1
        elif t0 == topics["slashed"]:
            slashed += 1
        elif t0 == topics["settled"] and len(w) >= 4:
            settled_here.append(i256(w[3]))
    if fee_here == 0:
        gained += sum(1 for alpha in settled_here if alpha > 0)

lines = [
    "# Sepolia e2e",
    "",
    "Counted from this run's transaction receipts.",
    "",
    "| Event | Count |",
    "| --- | --- |",
    "| Promotions to Funded | %d |" % promoted,
    "| FeeCrystallized with feeShares > 0 | %d |" % fees,
    "| Settles with alpha > 0 and no fee in that transaction | %d |" % gained,
    "| Freeze | %d |" % frozen,
    "| Slashed | %d |" % slashed,
    "",
]
if os.path.exists(meta_path):
    lines += ["", open(meta_path).read().rstrip(), ""]
open(summary_path, "w").write("\n".join(lines) + "\n")
PY
  if [[ ${#ALL_IDS[@]} -gt 0 && -n "$POOL" ]]; then
    {
      echo "## Stages after the run"
      echo
      local id
      for id in "${ALL_IDS[@]}"; do
        if read_progress "$id"; then
          echo "- strategy $id: $(stage_name "$STAGE"), eligible=$ELIGIBLE"
        else
          echo "- strategy $id: progress unread"
        fi
      done
      echo
    } >>"$SUMMARY"
  fi
  if [[ -f "$SUMMARY" ]]; then
    echo "----- e2e summary -----"
    cat "$SUMMARY"
  fi
}

trap 'write_summary || true' EXIT

EXPECTED=$(cast keccak "$(cast abi-encode "f(address,address,uint24,int24,address)" "$USDC" "$WETH" 0x800000 "$TICK_SPACING" "$HOOK")")
EXPECTED_L=$(printf '%s' "$EXPECTED" | tr '[:upper:]' '[:lower:]')
EXISTING=$(cast call "$HOOK" "getPoolIds()(bytes32[])" --rpc-url "$RPC" | tr '[:upper:]' '[:lower:]')
if printf '%s' "$EXISTING" | grep -q "${EXPECTED_L#0x}"; then
  echo "pool $EXPECTED_L already exists for tick spacing $TICK_SPACING on $HOOK" >&2
  echo "createPool would revert PoolExists. Spacing 10 is the live demo pool." >&2
  exit 2
fi

NONCE=$(cast nonce "$ADDR" --rpc-url "$RPC")
echo "sender=$ADDR nonce=$NONCE hook=$HOOK tickSpacing=$TICK_SPACING ethWei=$(cast balance "$ADDR" --rpc-url "$RPC")"

usdc_bal=$(token_balance "$USDC")
weth_bal=$(token_balance "$WETH")
if ! ge "$usdc_bal" "$NEED_USDC"; then
  echo "USDC balance is short of sensors, registration bonds, and postBonds" >&2
  exit 1
fi
if ! ge "$weth_bal" "$NEED_WETH"; then
  echo "WETH balance is short of the sensor reserve and postBonds" >&2
  exit 1
fi
usdc_allow=$(allowance_of "$USDC")
weth_allow=$(allowance_of "$WETH")
if ! ge "$usdc_allow" "$NEED_USDC"; then
  send "approve-usdc" "$USDC" "$(cast calldata "approve(address,uint256)" "$HOOK" "$MAX_UINT")" "$APPROVE_GAS" fatal
fi
if ! ge "$weth_allow" "$NEED_WETH"; then
  send "approve-weth" "$WETH" "$(cast calldata "approve(address,uint256)" "$HOOK" "$MAX_UINT")" "$APPROVE_GAS" fatal
fi

CREATE_SIG='createPool((address,address,int24,uint24,uint160,bool,bool,uint32,uint8,uint8,int24,uint16,uint8,uint16,uint16,uint16,uint16,uint256,(uint32,uint32,int128,int128,uint32,uint32,uint16,uint32,uint32,int128,uint32,uint16,uint32,uint256,uint256,uint8,uint16,uint32,uint32),(int24,int24,int24,uint32),uint256,uint256,uint256,uint256))'
# bMin=1000e6, bondReg=25e6, shadowV0=10000e6, sensors=1e6, seeds=0.
CREATE_TUPLE="($USDC,$WETH,$TICK_SPACING,3000,$SQRT_PRICE,true,true,60,16,0,0,3000,8,4000,2500,3000,1000,10000000000,(1,1,0,0,10000,10000,0,10000,2,1,10000,5000,12,1000000000,25000000,8,0,20,3600),(20,4000,2000,60),1000000,1000000,0,0)"

send "create-pool" "$HOOK" "$(cast calldata "$CREATE_SIG" "$CREATE_TUPLE")" "$GAS" fatal
POOL=$(log_topic "$LAST_RECEIPT" "$TOPIC_POOL" | tr '[:upper:]' '[:lower:]')
if [[ -z "$POOL" ]]; then
  echo "createPool receipt had no PoolCreated log" >&2
  exit 1
fi
if [[ "$POOL" != "$EXPECTED_L" ]]; then
  echo "pool id $POOL did not match computed id $EXPECTED_L" >&2
  exit 1
fi
echo "pool=$POOL"

register_one() {
  local label="$1" program="$2" params="$3" offset="$4" width="$5" fee="$6"
  local lower upper id_hex id
  read -r lower upper < <(around "$offset" "$width")
  echo "register $label lower=$lower upper=$upper fee=$fee"
  send "$label" "$HOOK" "$(reg "$program" "$params" "$lower" "$upper" "$fee")" "$GAS" fatal
  id_hex=$(log_topic "$LAST_RECEIPT" "$TOPIC_REG")
  if [[ -z "$id_hex" ]]; then
    echo "register $label receipt had no StrategyRegistered log" >&2
    exit 1
  fi
  id=$((16#${id_hex#0x}))
  ALL_IDS+=("$id")
  echo "registered $label id=$id"
  if [[ "$program" == "$ZERO" ]]; then
    INTENT_ID="$id"
  else
    PROG_IDS+=("$id")
  fi
}

# Same VolBand params as the Sepolia seed, fees forced to 2000. Widths 600 / 1200 / 2000.
register_one "vol-600" "$PROG" "$(band 2000000000000000000 3600 300000000000000000 200 2000 10000)" 0 600 2000
register_one "vol-1200" "$PROG" "$(band 3000000000000000000 3600 500000000000000000 600 6000 10000)" 0 1200 2000
register_one "vol-2000" "$PROG" "$(band 5000000000000000000 7200 800000000000000000 1000 8000 8000)" 0 2000 2000
register_one "intent-far" "$ZERO" "0x" 2000 400 0

{
  echo "hook=$HOOK"
  echo "pool=$POOL"
  echo "tickSpacing=$TICK_SPACING"
  echo "initialTick=$TICK"
  echo "epochLength=60"
  echo "strategies=${ALL_IDS[*]}"
  echo "programStrategies=${PROG_IDS[*]}"
  echo "intentStrategy=${INTENT_ID}"
} >"$META"

step=1
while ((step <= EPOCHS)); do
  echo "=== epoch step $step / $EPOCHS ==="
  roll_pool "$step" || true
  for id in "${ALL_IDS[@]}"; do
    if read_progress "$id" && { [[ "$STAGE" == "1" ]] || [[ "$STAGE" == "2" ]] || [[ "$STAGE" == "3" ]]; }; then
      send "settle-${id}-${step}" "$HOOK" "$(cast calldata "settle(uint256)" "$id")" "$GAS" soft || true
    else
      echo "skip settle $id stage=${STAGE:-unread}"
    fi
  done
  for id in "${PROG_IDS[@]}"; do
    send "poke-${id}-${step}" "$HOOK" "$(cast calldata "poke(uint256)" "$id")" "$GAS" soft || true
  done
  for id in "${ALL_IDS[@]}"; do
    if read_progress "$id" && [[ "$STAGE" == "1" && "$ELIGIBLE" == "1" ]]; then
      echo "shadow $id eligible; postBond 5000 USDC + 2 WETH"
      send "bond-${id}-${step}" "$HOOK" "$(cast calldata "postBond(uint256,uint256,uint256)" "$id" "$BOND_USDC" "$BOND_WETH")" "$GAS" soft || true
    fi
  done
  step=$((step + 1))
done

write_summary
