# Swap datasets (`data/`)

Real mainnet v4 swap flow, used by the flow simulator (`tenure flow`, B1.3) and by A's replay harness
(`contracts/test/replay/Replay.t.sol`, A5.3). Run it with `make -C contracts replay`. The last green
result is in `docs/contracts/replay.md`. `contracts/out/` is gitignored; the test rewrites it.

| File                                           | Chain          | Pool                                                                | Swaps  | Blocks                          |
| ---------------------------------------------- | -------------- | ------------------------------------------------------------------- | ------ | ------------------------------- |
| `data/unichain_ethusdc_61233331_61440000.json` | Unichain (130) | native ETH / USDC, fee 500, spacing 10, no hook — `0x3258f413…39d9` | 21,000 | 61,233,331 → 61,440,000 (~57 h) |
| `data/base_ethusdc_52620203_52700000.json`     | Base (8453)    | native ETH / USDC — `0x96d4b53a…8c0a`                               | 10,500 | 52,620,203 → 52,700,000 (~44 h) |

Base `meta.fee` and `meta.tickSpacing` are 500 and 10. Those two fields were not confirmed from an `Initialize` log (the public RPCs would not serve that lookup). Nothing in the math reads them.

`data/pools.json` is the registry written by `find-pool --save` (pool id → fee / tickSpacing / init block), used
by `fetch-swaps` when `--fee/--tick-spacing` are omitted.

## Schema

```jsonc
{
  "meta": {
    "chain": "unichain",
    "poolId": "0x…",
    "fromBlock": 61233331,
    "toBlock": 61440000,
    "tickSpacing": 10,
    "fee": 500,
  },
  "swaps": [
    {
      "block": 61233331,
      "ts": 1791981690,
      "zeroForOne": true,
      "amountSpecified": "45697418650590664", // exact-input amount of the input token, base units (decimal string)
      "sqrtPriceAfter": "3944703417063002272178382", // decimal string
      "tickAfter": -198165,
    },
  ],
}
```

- `block`, `ts`, `tickAfter` are JSON numbers; the two big integers are decimal strings.
- `zeroForOne = true` ⇔ the swapper paid token0 (native ETH). `amountSpecified = |negative delta|` of the
  input token from the pool's `Swap` event (the event reports the swapper's balance delta).
- Swaps are in on-chain order (`block`, `logIndex`); `ts` is the block timestamp (non-decreasing).
- The file is valid JSON written one swap per line (small diffs, ~160 B/swap).
- Foundry: `vm.parseJsonUint(json, ".swaps[i].amountSpecified")` works on the string fields;
  `vm.parseJsonUintArray` is not usable for the whole array because the string/number mix — read per-field arrays
  (e.g. `.swaps[*].block`) instead.

## Reproduce

```bash
# 1. find the pool (Initialize events; ranks by recent activity)
pnpm tenure find-pool --chain unichain --from 0 --to 61400000 --save
# 2. download the most recent N swaps before a pinned block
pnpm tenure fetch-swaps --chain unichain \
  --pool 0x3258f413c7a88cda2fa8709a589d221a80f6574f63df5a5b6774485d8acc39d9 \
  --to 61440000 --count 21000 --tick-spacing 10 --fee 500 --out data/unichain_ethusdc_<from>_<to>.json
# 3. validate
pnpm tenure validate-data --min-swaps 20000
```

RPCs: Unichain `https://mainnet.unichain.org` (10k-block `getLogs` window); Base
`https://base.gateway.tenderly.co` (archive, 1k-block window). Override with `UNICHAIN_MAINNET_RPC` /
`BASE_MAINNET_RPC`. The fetcher splits a window automatically when an RPC reports "range" / "too large" errors
and retries transient failures.

`tenure validate-data` checks: schema, monotone blocks and timestamps, non-zero amounts and prices, blocks
inside `meta` range, optional minimum size.
