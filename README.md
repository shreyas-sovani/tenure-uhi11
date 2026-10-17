# Tenure

A prop firm for liquidity providers, enforced by a Uniswap v4 hook. Managers prove themselves in shadow on live flow, earn capital by beating a passive liquidity twin, get paid only above a high-water mark, and get frozen and slashed when they do not.

The interface is frozen (`docs/contracts/interface-v1.md`, `abi/`). The product (this README's web and agent) is built against that ABI. Hook behaviour beyond the stub lands on Agent A's branch and is not claimed here until it is merged.

## Architecture

```mermaid
flowchart LR
  Depositor[Depositor wallet] --> Web[Next.js UI]
  Manager[Manager key] --> Agent[tenure CLI]
  Keeper[Keeper] --> Agent
  Web --> Hook[TenureHook]
  Agent --> Hook
  Hook --> PM[v4 PoolManager]
  Flow[Flow simulator] --> SwapTest[PoolSwapTest]
  SwapTest --> PM
```

Liquidity is hook-owned. A target is at most three legs (core, upper wing, lower wing) reshaped without a swap. Observations land once per epoch. The League holds funded strategies at reputation weights.

## Ladder

Shadow, on a refundable registration bond, is scored on live flow with a virtual ledger. Seeded requires evidence, consistency, a drawdown ceiling, and the manager's own bond. Funded is depositor capital. Freeze revokes the operator and reshapes to the pool DEFAULT. Slash burns bonded shares. The exact thresholds are per pool — the `/rules` page reads them from config, and `docs/math.md` has the formulas.

## Math

`agent/src/math` is the reference for PRD §7. `pnpm fixtures` writes `fixtures/*.json` and `docs/math.md`. Integers are decimal strings. Coverage on `agent/src/math` is gated at 95% lines.

## Addresses

| Chain                 | Status                                                                                         |
| --------------------- | ---------------------------------------------------------------------------------------------- |
| Anvil 31337           | `deployments/local.json` from `make -C contracts local` (stub hook until the core hook merges) |
| Unichain Sepolia 1301 | Not deployed yet                                                                               |
| Base Sepolia 84532    | Not deployed yet (reserved for the ERC-8004 sink)                                              |

`pnpm gen:readme` fills a generated address block when `deployments/unichain-sepolia.json` exists. Until then this table is the source of truth.

## How to run

Requirements: Node 20, pnpm 9, Foundry (for the contract side).

```bash
pnpm i
pnpm fixtures          # math fixtures + docs/math.md
pnpm tenure --help
pnpm --filter @tenure/web dev          # wallet connect, chain reads
NEXT_PUBLIC_MOCK=1 pnpm --filter @tenure/web dev   # demo book, no chain
```

Agent:

```bash
pnpm tenure keeper --pool "$POOL" --interval 15s --once
pnpm tenure flow --pool "$POOL" --dataset data/unichain_ethusdc_61233331_61440000.json --scale 0.01 --speed 20 --wallets 3 --dry-run
pnpm tenure manager --strategy 1 --brain volband --every 30s --once
pnpm tenure charts --in contracts/out/replay_results.json --out docs/replay
pnpm tenure control                    # 127.0.0.1:8787 for the admin flow buttons
pnpm demo:local                        # prints the anvil + make local + flow + keeper + managers sequence
pnpm demo:testnet                      # the one-liner for Unichain Sepolia once S5 exists
```

`KEEPER_PRIVATE_KEY` and `FLOW_PRIVATE_KEY` come from the environment (see `.env.example`). The manager uses `OPERATOR_PRIVATE_KEY`, then `FLOW_PRIVATE_KEY`, then anvil account #1. Never commit `.env`.

Datasets: `data/unichain_ethusdc_61233331_61440000.json` (21,000 swaps) and `data/base_ethusdc_52620203_52700000.json` (10,500). `pnpm tenure validate-data` checks monotone blocks and non-zero amounts.

## Tests

```bash
pnpm run ci     # lint, typecheck, agent vitest, web build
```

`pnpm ci` is a pnpm builtin, so the script is `pnpm run ci`. Contract tests are `make -C contracts ci` and belong to the protocol side.

Replay charts render from `replay_results.json` once the Foundry harness (S6) writes it. See `docs/replay/README.md`. There is no replay table in this README yet, because that artifact is not merged.

## Partner integrations

No partner integration is live in the contracts.

- Pyth: `tenure manager --brain pyth` reads the Hermes ETH/USD price and recenters a band. The on-chain `PythBandProgram` is not in this tree.
- ERC-8004: `tenure register-agent --uri https://…` prints the `register(string)` arguments for the Base Sepolia identity registry. The hook does not call `giveFeedback` yet.

## Prior art and credits

Uniswap v4-core, v4-periphery, and the v4-template. Solady. OpenZeppelin `uniswap-hooks` was considered and not used; the hook code is original. The τ-reset band follows the volatility-band literature. The ladder is a prop-firm structure (prove it, then get capital, then a high-water-mark fee, then a slash). Directional fees and high-water-mark fee shares have prior art in Arrakis, VolatilePair-style inventory fees, and fund accounting; the combination inside one exclusive hook is the product.

## Limitations

Shadow NAV is a counterfactual on other people's flow; it is diluted when the pool is thin (the capacity adjustment is P1 and not claimed as live). The demo uses mock tokens. Valuation is a short block-open mean, not an oracle. Intents can be front-run; lazy apply is P1. Testnet flow is replayed, not organic.

## License

MIT. See `LICENSE`.

## Video

<!-- VIDEO_URL -->

Owner records the demo. The script, shot list, and the "why a hook" slide are in `docs/video/`.
