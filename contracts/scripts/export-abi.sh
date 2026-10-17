#!/usr/bin/env bash
# Exports ABIs of the public contracts to ../abi/*.json (B reads only). Requires `forge build` + jq.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.foundry/bin:$PATH"
forge build >/dev/null
mkdir -p ../abi
for c in TenureHook VolBandProgram MockERC20; do
  if [ "$c" = "TenureHook" ]; then
    # Implementation forwarders cannot be `view` (delegatecall). Publish ITenureHook mutability on top of the
    # implementation ABI so hook callbacks stay and reads stay eth_call.
    forge inspect ITenureHook abi --json > /tmp/tenure-iface-abi.json
    f=$(ls out/*/"$c".json | head -1)
    python3 - "$f" /tmp/tenure-iface-abi.json "../abi/$c.json" <<'PY'
import json, sys
impl = json.load(open(sys.argv[1]))["abi"]
iface = json.load(open(sys.argv[2]))

def sig(item):
    if item.get("type") != "function":
        return None
    return item["name"] + "(" + ",".join(i["type"] for i in item.get("inputs", [])) + ")"

imap = {sig(i): i for i in iface if sig(i)}
have = set()
out = []
for item in impl:
    s = sig(item)
    if s and s in imap:
        item["stateMutability"] = imap[s]["stateMutability"]
        have.add(s)
    out.append(item)
for s, item in imap.items():
    if s not in have:
        out.append(item)
with open(sys.argv[3], "w") as fh:
    json.dump(out, fh, indent=2)
    fh.write("\n")
print(len(out))
PY
  else
    f=$(ls out/*/"$c".json | head -1)
    jq '.abi' "$f" > "../abi/$c.json"
  fi
  echo "abi/$c.json ($(jq 'length' ../abi/$c.json) entries)"
done
# optional P1 artifacts (exported when they exist)
for c in AllowlistGate ERC20BalanceGate PythBandProgram ERC8004Sink; do
  f=$(ls out/*/"$c".json 2>/dev/null | head -1 || true)
  [ -n "${f:-}" ] && { jq '.abi' "$f" > "../abi/$c.json"; echo "abi/$c.json"; }
done
exit 0
